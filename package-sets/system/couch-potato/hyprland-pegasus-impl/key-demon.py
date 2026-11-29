import argparse
import asyncio
import glob
import os
import subprocess
import evdev
from evdev import ecodes as e, UInput
import logging
logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

OVERLAY_NAMESPACES = {"logout_dialog", "launcher"}
MOONLIGHT_CLASS = "com.moonlight_stream.Moonlight"
MPV_CLASS = "mpv"

HOTKEYS = {
    "menu_in_moonlight": {e.BTN_TL, e.BTN_MODE},  # LB+Guide/xbox
    "menu": e.BTN_MODE  # Guide/xbox
}

# Overlay (wlogout / fuzzel) button -> keyboard key
OVERLAY_MAP = {
    e.BTN_A: e.KEY_ENTER,   # A
    e.BTN_B: e.KEY_ESC,     # B
    e.BTN_MODE: e.KEY_ESC,  # Guide/xbox closes overlay
}

# mpv + uosc button -> keyboard key
MPV_MAP = {
    e.BTN_A: e.KEY_ENTER,                    # A
    e.BTN_B: e.KEY_ESC,                      # B
    e.BTN_X: (e.KEY_LEFTCTRL, e.KEY_X),      # X
    e.BTN_Y: (e.KEY_LEFTCTRL, e.KEY_Y),      # Y
    e.BTN_SELECT: (e.KEY_LEFTCTRL, e.KEY_Q),
    e.BTN_TL: (e.KEY_LEFTCTRL, e.KEY_L),     # LB
    e.BTN_TR: (e.KEY_LEFTCTRL, e.KEY_R),     # RB
}


def flatten_keys(mapping):
    for target in mapping.values():
        if isinstance(target, tuple):
            yield from target
        else:
            yield target


ALL_KEYS = list({
    e.KEY_UP, e.KEY_DOWN, e.KEY_LEFT, e.KEY_RIGHT,
    *flatten_keys(OVERLAY_MAP), *flatten_keys(MPV_MAP),
})

ui = UInput({e.EV_KEY: ALL_KEYS}, name="couch-gamepad-kbd")

state = {
    "main_menu": "",
    "active_class": "",
    "overlay_layers": 0,
    "devices": {},  # path -> InputDevice
    "grabbed": set(),
}


def current_mode():
    if state["overlay_layers"] > 0:
        return "overlay"
    if state["active_class"] == MPV_CLASS:
        return "mpv"
    if state["active_class"] == MOONLIGHT_CLASS:
        return "moonlight"
    return "passthrough"


def sync_grabs():
    want_grab = current_mode() in ("overlay", "mpv")
    for path, dev in list(state["devices"].items()):
        try:
            if want_grab and path not in state["grabbed"]:
                dev.grab()
                state["grabbed"].add(path)
            elif not want_grab and path in state["grabbed"]:
                dev.ungrab()
                state["grabbed"].discard(path)
        except OSError:
            state["grabbed"].discard(path)


def send_key(target, value):
    if value not in (0, 1):
        return
    keys = target if isinstance(target, tuple) else (target,)
    order = keys if value == 1 else reversed(keys)
    for k in order:
        ui.write(e.EV_KEY, k, value)
    ui.syn()


def launch_menu():
    logging.info("launching menu (mode=%s, active=%s)", current_mode(), state["active_class"])
    subprocess.Popen([state["main_menu"]], start_new_session=True)


def is_gamepad(dev):
    caps = dev.capabilities()
    keys = caps.get(e.EV_KEY, [])
    return e.BTN_SOUTH in keys and (e.BTN_START in keys or e.BTN_MODE in keys)


async def watch_hyprland():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    sock_path = f"{runtime}/hypr/{sig}/.socket2.sock"

    while True:
        try:
            reader, _ = await asyncio.open_unix_connection(sock_path)
            while line := await reader.readline():
                msg = line.decode("utf-8", errors="ignore").strip()
                if msg.startswith("activewindow>>"):
                    cls = msg.split(">>", 1)[1].split(",", 1)[0]
                    state["active_class"] = cls
                    sync_grabs()
                elif msg.startswith("openlayer>>"):
                    ns = msg.split(">>", 1)[1]
                    if ns in OVERLAY_NAMESPACES:
                        state["overlay_layers"] += 1
                        sync_grabs()
                elif msg.startswith("closelayer>>"):
                    ns = msg.split(">>", 1)[1]
                    if ns in OVERLAY_NAMESPACES:
                        state["overlay_layers"] = max(0, state["overlay_layers"] - 1)
                        sync_grabs()
        except (OSError, ConnectionError):
            await asyncio.sleep(1)


async def read_gamepad(path, dev):
    pressed = set()
    hat_keys = {e.ABS_HAT0X: None, e.ABS_HAT0Y: None}

    try:
        async for ev in dev.async_read_loop():
            mode = current_mode()

            if ev.type == e.EV_KEY:
                if ev.value == 1:
                    pressed.add(ev.code)
                elif ev.value == 0:
                    pressed.discard(ev.code)

                # Overlay trigger (only on press-down)
                if ev.value == 1 and mode != "overlay":
                    if mode == "moonlight":
                        if HOTKEYS["menu_in_moonlight"].issubset(pressed):
                            launch_menu()
                            continue
                    elif ev.code == HOTKEYS["menu"]:
                        launch_menu()
                        continue

                # Forward mapped buttons when grabbed
                if mode == "overlay" and ev.code in OVERLAY_MAP:
                    send_key(OVERLAY_MAP[ev.code], ev.value)
                elif mode == "mpv" and ev.code in MPV_MAP:
                    send_key(MPV_MAP[ev.code], ev.value)

            elif ev.type == e.EV_ABS and ev.code in (e.ABS_HAT0X, e.ABS_HAT0Y):
                if mode not in ("overlay", "mpv"):
                    # Ensure no arrow key stays stuck after leaving grabbed mode
                    old = hat_keys[ev.code]
                    if old is not None:
                        send_key(old, 0)
                        hat_keys[ev.code] = None
                    continue

                if ev.code == e.ABS_HAT0X:
                    new = e.KEY_LEFT if ev.value < 0 else (e.KEY_RIGHT if ev.value > 0 else None)
                else:
                    new = e.KEY_UP if ev.value < 0 else (e.KEY_DOWN if ev.value > 0 else None)

                old = hat_keys[ev.code]
                if new == old:
                    continue
                if old is not None:
                    send_key(old, 0)
                if new is not None:
                    send_key(new, 1)
                hat_keys[ev.code] = new
    except OSError:
        pass
    finally:
        state["grabbed"].discard(path)
        state["devices"].pop(path, None)
        try:
            dev.close()
        except OSError:
            pass


async def scan_devices():
    while True:
        for path in glob.glob("/dev/input/event*"):
            if path in state["devices"]:
                continue
            try:
                dev = evdev.InputDevice(path)
                if is_gamepad(dev):
                    state["devices"][path] = dev
                    sync_grabs()
                    asyncio.create_task(read_gamepad(path, dev))
                else:
                    dev.close()
            except OSError:
                pass
        await asyncio.sleep(2)


async def run():
    await asyncio.gather(watch_hyprland(), scan_devices())


def main():
    parser = argparse.ArgumentParser(description="Couch gamepad evdev-to-uinput daemon")
    parser.add_argument("main_menu", help="Path to the main overlay menu executable")
    args = parser.parse_args()

    state["main_menu"] = args.main_menu
    asyncio.run(run())


if __name__ == "__main__":
    main()
