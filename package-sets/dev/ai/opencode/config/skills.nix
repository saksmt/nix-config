{
  features,
  lib,
  config,
  ...
}:
with features;
let
  forFeature = feature: lib.optionalAttrs feature.isEnabled;
  cfg = config.opencode.skills;
in
forFeature dev.common {
  options.opencode.skills.rootDirectories = lib.mkOption {
    type = lib.types.listOf (lib.types.pathWith { });
  };

  config.home.file = builtins.foldl' (a: b: a // b) { } (
    builtins.concatMap (
      skillRoot:
      (lib.pipe skillRoot [
        builtins.readDir
        (lib.filterAttrs (_: type: type != "regular"))
        builtins.attrNames
        (builtins.map (skill: {
          ".config/opencode/skills/${skill}/SKILL.md" = lib.mkIf config.opencode.config-management.enable {
            source = "${skillRoot}/${skill}/SKILL.md";
          };
        }))
      ])
    ) cfg.rootDirectories
  );
}
