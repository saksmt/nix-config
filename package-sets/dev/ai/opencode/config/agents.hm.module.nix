{
  features,
  lib,
  config,
  pkgs,
  ...
}:
with features;
let
  forFeature = feature: lib.optionalAttrs feature.isEnabled;
  jsonFormat = pkgs.formats.json { };
in
forFeature dev.common {
  options.opencode.agents = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          opencode = lib.mkOption { type = jsonFormat.type; };
          meta = lib.mkOption {
            type = jsonFormat.type;
            default = { };
          };
        };
      }
    );
  };

  config.opencode.confd."000-shared/agents" = {
    agents = builtins.mapAttrs (_: cfg: cfg.opencode) config.opencode.agents;
  };
}
