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
  opencode.plugins.ban-subagent-model-switch.allow-list = [
    { master = "build"; slave = "*"; allowed-models = [ "INHERIT" ]; }
  ];
  opencode.confd."000-shared/base" = {
    agents = {
      general.permissions = [
        {
          action = "subagent";
          resource = "*";
          effect = "allow";
        }
      ];
      build.permissions = [
        {
          action = "subagent";
          resource = "general";
          effect = "allow";
        }
      ];
      plan.permissions =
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
        in
        (builtins.concatMap (path: [
          {
            action = "edit";
            resource = path;
            effect = "allow";
          }
          {
            action = "edit";
            resource = builtins.substring 3 (-1) path;
            effect = "allow";
          }
        ]) planPaths)
        ++ [
          {
            action = "submit_plan";
            resource = "*";
            effect = "deny";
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
          {
            action = "subagent";
            resource = "research";
            effect = "allow";
          }
        ];
    };
    experimental = {
      todo = true;
      subagent_depth = 3;
    };
    share = "disabled";
    update = "disable";
    permissions = [
      {
        action = "external_directory";
        resource = "*";
        effect = "ask";
      }
      {
        action = "subagent";
        resource = "general";
        effect = "ask";
      }
    ];
    instructions = [
      "AGENTS.local.md"
      "AGENTS.md"
    ];
  };

  opencode.cli = {
    theme = {
      name = "catppuccin-${config.catppuccin.flavor}";
      mode = "system";
    };
    session = {
      verbosity = "high";
      thinking = "hide";
    };
    tabs = {
      layout = "vertical";
      mode = "auto";
      scope = "cwd";
    };
    attention = {
      notifications = true;
    };
    animations = true;
    prompt = {
      editor = true;
    };
    experimental = {
      client-mcp = true;
      session-find = true;
    };
    keybinds = {
      "app.exit" = "ctrl+d";
      "session.list" = "ctrl+e";
      "session.interrupt" = "ctrl+c";
      "model.list" = "ctrl+m";
      "variant.list" = "ctrl+shift+m";
      "agent.list" = "ctrl+space";
      "opencode.status" = "<leader>s";
      "prompt.editor" = "<leader>ctrl+e";
      "theme.switch" = "none";
      "command.palette.show" = "ctrl+shift+a";
      "terminal.toggle" = "alt+f12";

      # fix home/end and ctrl navigation/selection
      "input.line.home" = "home";
      "input.line.end" = "end";
      "input.select.word.forward" = "ctrl+shift+right";
      "input.select.word.backward" = "ctrl+shift+left";
      "input.select.line.home" = "shift+home";
      "input.select.line.end" = "shift+end";

      "input.buffer.home" = "ctrl+home";
      "input.buffer.end" = "ctrl+end";
      "input.select.buffer.home" = "ctrl+shift+home";
      "input.select.buffer.end" = "ctrl+shift+end";
      "input.select.all" = "ctrl+a";

      "session.first" = "alt+home";
      "session.last" = "alt+end";
      "session.message.previous" = "alt+up";
      "session.message.next" = "alt+down";
      "session.messages_last_user" = "none";

      "prompt.stash" = "ctrl+q";
      "prompt.stash.list" = "ctrl+t";

      "prompt.submit" = "ctrl+return";
      "input.newline" = "shift+return";

      "terminal.suspend" = "alt+z";
      "input.undo" = "ctrl+z";
      "input.redo" = "ctrl+shift+z";

      "input.delete" = "delete";
      "input.delete.line" = "shift+delete";
    };
  };
}
