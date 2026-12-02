{
  lib,
  config,
  pkgs,
  ...
}:
let
  os-config = config;
  jsonGen = lib.generators.toJSON { };
  toINI = lib.generators.toINI { };
  writeIni = path: value: pkgs.writeText path (toINI value);
  toJsonLines = list: builtins.concatStringsSep "\n" (builtins.map jsonGen list);
  writeJsonLines =
    path: list: pkgs.writeText path (builtins.concatStringsSep "\n" (builtins.map jsonGen list));
  fuzzelConfig = writeIni "fuzzel.ini" {
    main = {
      layer = "overlay";
      font = "sans:size=28";
      dpi-aware = "no";
      width = 36;
      lines = 10;
      horizontal-pad = 48;
      vertical-pad = 32;
      inner-pad = 16;
      icons-enabled = "yes";
    };
    colors = {
      background = "1c1c24ee";
      text = "e0e0e0ff";
      selection = "2c3e50ff";
      selection-text = "ffffffff";
      border = "61afefff";
    };
    border = {
      width = 4;
      radius = 20;
    };
  };
  audioMenu = pkgs.writeShellScript "audio-menu" ''
    ${lib.getExe pkgs.pwmenu} \
      --interactive \
      --launcher custom \
      --launcher-command "${lib.getExe pkgs.fuzzel} -d --config=${fuzzelConfig} --placeholder '{hint}'"
  '';
  style = pkgs.writeText "style.css" ''
    * {
        background-image: none;
        box-shadow: none;
    }

    window {
        background-color: rgba(12, 12, 16, 0.85);
    }

    button {
        color: #e0e0e0;
        background-color: #1c1c24;
        border: 4px solid #30303d;
        border-radius: 24px;
        margin: 28px;
        font-size: 42px;
        font-weight: 600;
        background-repeat: no-repeat;
        background-position: center 35%;
        background-size: 22%;
    }

    button:focus,
    button:active,
    button:hover {
        background-color: #2c3e50;
        border-color: #61afef;
        color: #ffffff;
        outline-style: none;
    }

    /* Optional: map icons per label (matches "label" in the .layout files)
    #close     { background-image: image(url("/path/to/close.svg")); }
    #audio     { background-image: image(url("/path/to/audio.svg")); }
    #power     { background-image: image(url("/path/to/power.svg")); }
    #resume    { background-image: image(url("/path/to/resume.svg")); }
    #toDesktop { background-image: image(url("/path/to/logout.svg")); }
    #suspend   { background-image: image(url("/path/to/suspend.svg")); }
    #reboot    { background-image: image(url("/path/to/reboot.svg")); }
    #shutdown  { background-image: image(url("/path/to/shutdown.svg")); }
    */
  '';
  wlogoutMenu = pkgs.writeShellScript "wlogout-couch-menu" ''
    ${lib.getExe pkgs.wlogout} --protocol layer-shell -b "''${2:-2}" -l "''${1}" -C ${style}
  '';
  powerMenuConfig = writeJsonLines "power.json" [
    {
      label = "suspend";
      action = "systemctl sleep";
      text = "Suspend";
    }
    {
      label = "toDesktop";
      action = "uwsm stop";
      text = "Switch to Desktop";
    }
    {
      label = "shutdown";
      action = "systemctl poweroff";
      text = "Shutdown";
    }
    {
      label = "reboot";
      action = "systemctl reboot";
      text = "Reboot";
    }
  ];
  mainMenu = pkgs.writeShellScript "couch-menu" ''
    tmp=$(mktemp /tmp/wlogout-main.XXXXXX.json)
    trap 'rm -f "$tmp"' EXIT

    win_json=$(hyprctl activewindow -j 2>/dev/null || echo '{}')
    pid=$(${lib.getExe pkgs.jq} -r '.pid // empty' <<< "$win_json")
    title=$(${lib.getExe pkgs.jq} -r '.title // "App"' <<< "$win_json")

    close_cmd="true"
    if [ -n "$pid" ]; then
      close_cmd="kill $pid"
    fi

    ${lib.getExe pkgs.jq} -cn \
      --arg close_cmd "$close_cmd" \
      --arg close_text "Close $title" \
      --arg audio_cmd "${audioMenu}" \
      --arg power_cmd "${wlogoutMenu} ${powerMenuConfig} 4" \
      '
        { label: "resume", action: "true", text: "Resume" },
        { label: "close", action: $close_cmd, text: $close_text },
        { label: "audio", action: $audio_cmd, text: "Audio Settings" },
        { label: "power", action: $power_cmd, text: "Power" }
      ' > "$tmp"

    ${wlogoutMenu} "$tmp" 2
  '';
  keyDemon = pkgs.callPackage ./key-demon.nix { };
in
{
  module-for = [ "nixos" ];

  imports = [
    (import ../../../gui/setup/hyprland.nix)
  ];
  environment.sessionVariables = {
    NIXOS_OZONE_WL = lib.mkDefault "1";
    MOZ_ENABLE_WAYLAND = lib.mkDefault "1";
    ELECTRON_OZONE_PLATFORM_HINT = lib.mkDefault "auto";
    QT_QPA_PLATFORM = "wayland;xcb";
  };

  hardware.uinput.enable = true;
  users.users.potato.extraGroups = [ "uinput" ];
  programs.steam.enable = lib.mkDefault true;
  programs.steam.extest.enable = true;

  services.displayManager.defaultSession = "hyprland-uwsm";
  home-manager.users.${os-config.environment.couch-potato.user.name} = { pkgs, config, ... }: {
    xdg.configFile."pegasus-frontend/metafiles/menu.metadata.pegasus.txt".text = ''
      collection: Tmp
      file: ${mainMenu}

      game: Menu
      launch: ${mainMenu}
      file: ${mainMenu}
    '';
    xdg.configFile."pegasus-frontend/metafiles/apps.metadata.pegasus.txt".text = ''
      collection: apps
      ${builtins.concatStringsSep "\n" (builtins.map (it: "file: ${it.target}") (builtins.attrValues config.programs.steam.config.nonSteamApps))}

      ${builtins.concatStringsSep "\n\n" (builtins.map (it:
        let name = it.name;
            file = it.target;
            artwork = it.artwork;
        in ''
          game: ${name}
          launch: ${file}
          file: ${file}
          assets.steam: ${artwork.header}
          assets.poster: ${artwork.cover}
          assets.tile: ${artwork.icon}
        ''
      ) (builtins.attrValues config.programs.steam.config.nonSteamApps))}
    '';
    xdg.configFile."uwsm/env".source =
      "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh";
    programs.pegasus-frontend.enable = true;

    wayland.windowManager.hyprland = {
      enable = true;
      systemd.enable = false;

      # managed through nixos
      package = null;
      portalPackage = null;

      configType = "lua";
      extraConfig =
        let
          launchPegasus = pkgs.writeShellScript "couch-pegasus" ''
            systemd-cat -t pegasus-couch ${lib.getExe config.programs.pegasus-frontend.package}
            # line below is only called when steam exits entirely
            uwsm stop
          '';
          launchKeyDemon = pkgs.writeShellScript "key-demon" ''
            systemd-cat -t key-demon ${lib.getExe keyDemon} ${mainMenu}
          '';
          toLua = lib.generators.toLua { };
        in
        ''
          local game_launcher = ${toLua launchPegasus}
          local key_demon = ${toLua launchKeyDemon}
          local outputs = ${toLua os-config.environment.couch-potato.outputs};
          local active_output = nil
          local enforcing_ws = false

          local function enforce_workspace_one()
            if enforcing_ws then return end
            enforcing_ws = true

            -- Pull any stray windows on other workspaces back to workspace 1
            for _, w in ipairs(hl.get_windows()) do
              if w.workspace and w.workspace.id ~= 1 then
                hl.dispatch(hl.dsp.window.move({ window = w, workspace = 1, follow = false }))
              end
            end

            -- Snap active view back to workspace 1
            local active_ws = hl.get_active_workspace()
            if not active_ws or active_ws.id ~= 1 then
              hl.dispatch(hl.dsp.focus({ workspace = 1 }))
            end

            enforcing_ws = false
          end

          local function format_mode(out)
            if out.resolution and out['refresh-rate'] then
              return out.resolution .. "@" .. tostring(out['refresh-rate'])
            elseif out.resolution then
              return out.resolution
            else
              return "preferred"
            end
          end

          local function sync_outputs()
            -- { all = true } includes physically connected outputs that are currently disabled
            local monitors = hl.get_monitors({ all = true })
            local connected = {}
            for _, m in ipairs(monitors) do
              connected[m.name] = true
            end

            -- Pick highest-priority connected output
            local chosen = nil
            for _, out in ipairs(outputs) do
              if connected[out.name] then
                chosen = out
                break
              end
            end

            if not chosen or chosen.name == active_output then
              return
            end

            -- Enable chosen output first so Hyprland never has 0 active monitors
            hl.monitor({
              output = chosen.name,
              disabled = false,
              mode = format_mode(chosen),
              position = "auto",
              scale = 1,
              bitdepth = chosen.hdr and 10 or 8,
              supports_hdr = chosen.hdr and 0 or -1, -- 0 = auto, -1 = off
              vrr = chosen.vrr and 2 or 0,           -- 2 = fullscreen only, 0 = off
            })

            -- Disable every other connected output
            for name, _ in pairs(connected) do
              if name ~= chosen.name then
                hl.monitor({ output = name, disabled = true })
              end
            end

            active_output = chosen.name
            enforce_workspace_one()
          end

          local any_with_hdr = false
          for _, output in ipairs(outputs) do
            if output.hdr then
              any_with_hdr = true
              break
            end
          end

          local any_with_vrr = false
          for _, output in ipairs(outputs) do
            if output.vrr then
              any_with_vrr = true
              break
            end
          end

          hl.config({
            render = {
              cm_enabled = true,
              cm_auto_hdr = any_with_hdr and 1 or 0,
            },
            general = {
              layout = "monocle",
              gaps_in = 0,
              gaps_out = 0,
              border_size = 0,
            },
            input = {
              -- todo: unhardcode
              kb_layout = "us,ru",
              kb_options = "grp:alt_shift_toggle",
            },
            decoration = {
              rounding = 0,
            },
            animations = {
              enabled = false,
            },
            cursor = {
              inactive_timeout = 3,
            },
            misc = {
              disable_hyprland_logo = true,
              disable_splash_rendering = true,
              vrr = any_with_vrr and 1 or 0,
              focus_on_activate = true,
              on_focus_under_fullscreen = 2,
            },
            ecosystem = {
              no_update_news = true,
              no_donation_nag = true,
            },
          })

          hl.on("monitor.added", sync_outputs)
          hl.on("monitor.removed", sync_outputs)

          hl.on("hyprland.start", function()
            sync_outputs()
            hl.exec_cmd(game_launcher)
            hl.exec_cmd(key_demon)
          end)

          -- Fires after monitor enable/disable/hotplug settles (fixes the boot race)
          hl.on("monitor.layout_changed", enforce_workspace_one)

          -- Fires if anything ever switches focus away from workspace 1
          hl.on("workspace.active", function(ws)
            if ws and ws.id ~= 1 then
              enforce_workspace_one()
            end
          end)

          -- Fires if a new or migrated window lands on another workspace
          hl.on("window.open", function(w)
            if w and w.workspace and w.workspace.id ~= 1 then
              enforce_workspace_one()
            end
          end)

          hl.on("window.move_to_workspace", function(_, ws)
            if ws and ws.id ~= 1 then
              enforce_workspace_one()
            end
          end)
        '';
    };
  };
}
