{
  features,
  lib,
  flake-inputs,
  ...
}:
with features;
let
  forFeature = feature: lib.optionalAttrs feature.isEnabled;
  magicless-agents = flake-inputs.magicless-agents;
  agents = "${magicless-agents}/agents";
  skills = "${magicless-agents}/skills";
in
forFeature dev.common {
  module-for = [ "hm" ];

  opencode.skills.rootDirectories = [ skills ];
  opencode.agents =
    let
      planPaths = [
        "**/plans/**"
        "**/plan/**"
        "**/brainstorming/**"
        "**/thoughts/**"
        "**/notes/**"
        "**/drafts/**"
        "**/ideas/**"
        "**/thought/**"
        "**/note/**"
        "**/draft/**"
        "**/idea/**"
        "**/specs/**"
        "**/spec/**"
        "**/specification/**"
        "**/specifications/**"
        "**/handoff/**"
      ];
      planPermissions =
        action: effect:
        builtins.concatMap (path: [
          {
            action = action;
            effect = effect;
            resource = path;
          }
          {
            action = action;
            effect = effect;
            resource = builtins.substring 3 (-1) path;
          }
        ]) planPaths;
    in
    rec {
      brainstorm = {
        meta.temperature = 0.7;
        opencode = {
          description = ''Turns vague feature ideas into an approved high-level feature spec through structured interviewing. Use for vague or large features, "let's design X", unclear requirements.'';
          mode = "primary";
          system = "{file:${agents}/brainstorm.md}";
          permissions = [
            {
              action = "edit";
              resource = "*";
              effect = "deny";
            }
          ]
          ++ (planPermissions "edit" "allow")
          ++ [
            {
              action = "submit_plan";
              resource = "*";
              effect = "allow";
            }
            {
              action = "shell";
              resource = "*";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "*";
              effect = "deny";
            }
            {
              action = "subagent";
              resource = "researcher";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "explore";
              effect = "allow";
            }
          ];
        };
      };
      decompose = {
        meta.temperature = 0.3;
        opencode = {
          description = "Decomposes an approved specification into architecture decisions and isolated implementation steps with verifiable DoD. Use after brainstorming, or when a specification exists and needs an implementation plan.";
          mode = "primary";
          system = "{file:${agents}/decompose.md}";
          permissions = [
            {
              action = "edit";
              resource = "*";
              effect = "deny";
            }
          ]
          ++ (planPermissions "edit" "allow")
          ++ [
            {
              action = "submit_plan";
              resource = "*";
              effect = "allow";
            }
            {
              action = "shell";
              resource = "*";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "*";
              effect = "deny";
            }
            {
              action = "subagent";
              resource = "researcher";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "explore";
              effect = "allow";
            }
          ];
        };
      };
      orchestrate = {
        meta.temperature = 0.1;
        opencode = {
          description = "Drives implementation of a spec directory step by step — schedules steps, spawns implementer/reviewer subagents, runs gates, manages feedback files, proposes commits. Use when a decomposition is approved and ready to build.";
          mode = "primary";
          system = "{file:${agents}/orchestrate.md}";
          permissions = [
            {
              action = "submit_plan";
              resource = "*";
              effect = "deny";
            }
            {
              action = "shell";
              resource = "*";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "*";
              effect = "allow";
            }
          ];
        };
      };
      implementer = {
        meta.temperature = 0.2;
        opencode = {
          description = "Implements a single implementation step, verifies its DoD with real command output, and reports structured results. Spawned by the orchestrate agent";
          mode = "subagent";
          system = "{file:${agents}/implementer.md}";
          steps = 50;
          permissions = [
            {
              action = "edit";
              resource = ".git/**";
              effect = "deny";
            }
            {
              action = "submit_plan";
              resource = "*";
              effect = "deny";
            }
            {
              action = "shell";
              resource = "*";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "*";
              effect = "deny";
            }
            {
              action = "subagent";
              resource = "explore";
              effect = "allow";
            }
          ];
        };
      };
      implementer-flash = implementer // {
        opencode = implementer.opencode // {
          steps = 25;
        };
      };
      reviewer = {
        meta.temperature = 0.2;
        opencode = {
          description = "Reviews one implemented step in phases — mechanical gate, decomposition compliance, code quality — and returns a structured severity-tagged report. Spawned by the orchestrate agent";
          mode = "subagent";
          system = "{file:${agents}/reviewer.md}";
          steps = 30;
          permissions = [
            {
              action = "edit";
              resource = "*";
              effect = "deny";
            }
            {
              action = "submit_plan";
              resource = "*";
              effect = "deny";
            }
            {
              action = "shell";
              resource = "*";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "*";
              effect = "deny";
            }
            {
              action = "subagent";
              resource = "researcher";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "explore";
              effect = "allow";
            }
          ];
        };
      };
      researcher = {
        meta.temperature = 0.2;
        opencode = {
          description = ''Deep codebase/SDK/API investigation with judgment — answers "explain/assess" questions with evidence-cited findings. Use for questions grep can't answer (API surfaces, behavior verification, impact assessment).'';
          mode = "subagent";
          system = "{file:${agents}/researcher.md}";
          steps = 30;
          permissions = [
            {
              action = "edit";
              resource = "*";
              effect = "deny";
            }
            {
              action = "submit_plan";
              resource = "*";
              effect = "deny";
            }
            {
              action = "shell";
              resource = "*";
              effect = "allow";
            }
            {
              action = "subagent";
              resource = "*";
              effect = "deny";
            }
            {
              action = "subagent";
              resource = "explore";
              effect = "allow";
            }
          ];
        };
      };
    };
}
