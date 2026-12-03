{
  features,
  lib,
  config,
  ...
}:
with features;
let
  forFeature = feature: lib.optionalAttrs feature.isEnabled;
in
forFeature dev.common {
  opencode.confd."000-shared/mcp" = {
    mcp = {
      servers = {
        grep-app = {
          type = "remote";
          url = "https://mcp.grep.app";
        };
        context7 = {
          type = "remote";
          url = "https://mcp.context7.com/mcp";
        };
      };
      timeout = {
        catalog = 3000;
        execution = 300000;
      };
    };
  };
}
