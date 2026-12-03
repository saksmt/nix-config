{
  features,
  config,
  lib,
  pkgs,
  ...
}:
with features;
let
  forFeature = feature: lib.optionalAttrs feature.isEnabled;
  jsonFormat = pkgs.formats.json { };
in
forFeature dev.common {
  config.opencode.confd."000-shared/plugins" = {
    plugins = lib.mkIf (config.opencode.plugins.plannotator.enable) [
      {
        package = "@plannotator/opencode@0.29.15";
        options = config.opencode.plugins.plannotator.settings;
      }
    ];
  };
  config.home.file.".config/opencode/plugins/full-codemode.ts" =
    lib.mkIf config.opencode.plugins.full-codemode.enable
      {
        text = ''
          export default {
            id: "full-codemode",
            async setup(ctx) {
              await ctx.tool.transform(editor => {
                ${lib.generators.toJSON { } config.opencode.plugins.full-codemode.tools}.forEach(id => {
                  editor.update(id, tool => {
                    tool.options = { ...tool.options, codemode: true };
                  })
                })
              })
            }
          }
        '';
      };

  config.home.file.".config/opencode/plugins/subagent-model-switch-ban.ts" =
    lib.mkIf config.opencode.plugins.ban-subagent-model-switch.enable
      {
        text = ''
          export default {
            id: "subagent-model-switch-ban",
            async setup(ctx) {
              const allowList = ${
                lib.generators.toJSON { } (
                  lib.pipe config.opencode.plugins.ban-subagent-model-switch.allow-list [
                    (builtins.groupBy (it: it.master))
                    (builtins.mapAttrs (_: builtins.groupBy (it: it.slave)))
                    (builtins.mapAttrs (_: builtins.mapAttrs (_: builtins.concatMap (it: it.allowed-models))))
                  ]
                )
              };
              await ctx.tool.hook("execute.before", async (toolCall) => {
                if (toolCall.tool !== "subagent") {
                  return
                }

                if (!toolCall.input.model) {
                  return
                }

                const allowedModels = new Set([
                  ...(allowList[toolCall.agent]?.[toolCall.input.agent] ?? []),
                  ...(allowList["*"]?.[toolCall.input.agent] ?? []),
                  ...(allowList[toolCall.agent]?.["*"] ?? []),
                ]);
                if (allowedModels.has(toolCall.input.model)) {
                  return
                }

                if (allowedModels.has("INHERIT")) {
                  const currentModel = (await ctx.session.get({ sessionID: toolCall.sessionID })).model;
                  const currentModelVariantSuffix = currentModel.variant === null || currentModel.variant === undefined ? "" : `#''${currentModel.variant}`
                  const currentProviderAndModel = `''${currentModel.providerID}/''${currentModel.id}`;
                  const currentModelString = `''${currentProviderAndModel}''${currentModelVariantSuffix}`;

                  if (currentModelString === toolCall.input.model) {
                    return
                  }
                  if (currentModelVariantSuffix === "#default" && currentProviderAndModel === toolCall.input.model) {
                    return
                  }
                  allowedModels.add(currentModelVariantSuffix === "#default" ? currentProviderAndModel : currentModelString)
                  allowedModels.delete("INHERIT")
                }

                if (allowedModels.size === 0) {
                  throw `PERMISSION DENIED: Changing model is not allowed for ''${toolCall.input.agent}`
                }

                throw `PERMISSION DENIED: ''${toolCall.input.model} is not allowed for ''${toolCall.input.agent} subagent. Allowed models are: ''${([...allowedModels]).join(", ")}`
              });
            }
          }
        '';
      };

  options.opencode.plugins.ban-subagent-model-switch = {
    enable = lib.mkEnableOption "ban subagent model switch" // {
      default = true;
    };
    allow-list = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            master = lib.mkOption {
              type = lib.types.str;
            };
            slave = lib.mkOption {
              type = lib.types.str;
            };
            allowed-models = lib.mkOption {
              type = lib.types.listOf lib.types.str;
            };
          };
        }
      );
    };
  };

  options.opencode.plugins.full-codemode = {
    enable = lib.mkEnableOption "builtin tools in codemode" // {
      default = true;
    };
    tools = lib.mkOption {
      description = "Tools to enable in codemode";
      type = lib.types.listOf lib.types.str;
      default = [
        "read"
        "grep"
        "glob"

        "edit"
        "write"
        "patch"

        "webfetch"
        "websearch"
      ];
    };
  };

  options.opencode.plugins.plannotator = {
    enable = lib.mkEnableOption "plannotator" // {
      default = true;
    };
    settings = lib.mkOption {
      type = jsonFormat.type;
      default = {
        workflow = "user-managed";
      };
      description = "opencode plannotator configuration";
    };
  };
}
