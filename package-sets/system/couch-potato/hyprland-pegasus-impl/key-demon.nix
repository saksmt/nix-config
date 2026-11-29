{
  writers,
  python3Packages,
}:
writers.writePython3Bin "couch-gamepad" {
  libraries = [ python3Packages.evdev ];
  flakeIgnore = [
    "E501"
    "W503"
  ];
} (builtins.readFile ./couch-gamepad.py)
