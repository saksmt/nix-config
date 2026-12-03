{ nixos-hardware, feature-definitions, ... }:
rec {
  imports = [
    {
      hardware.nvidia = {
        open = true;
        modesetting.enable = true;
      };

      services.xserver.videoDrivers = [ "nvidia" ];
    }
    ({ pkgs, ... }: {
      system.stateVersion = "26.05";

      users.users.smt.shell = pkgs.zsh;
      users.users.root.shell = pkgs.zsh;

      services.udev.extraRules = ''
        KERNEL=="hidraw*", SUBSYSTEM=="hidraw", MODE="0666", TAG+="uaccess", TAG+="udev-acl", GROUP="users"

        # AMD Ryzen tuning
        # Instruct the scheduler to prefer the high-frequency CCD (CCD1) over the V-Cache CCD (CCD0), "cache" is alternative value
        SUBSYSTEM=="platform", DRIVER=="amd_x3d_vcache", ATTR{amd_x3d_mode}="frequency"
      '';

      boot.kernelParams = [ "amd_pstate=active" ];
      boot.kernel.sysctl = {
        # more than enough memory to not overrely on swap
        "vm.swappiness" = 20;
      };
    })
  ];

  users.users.smt = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "docker"
      "kvm"
      "adbusers"
      "input"
      "audio"
      "render"
    ];
  };

  home-manager.users.smt =
    { pkgs, ... }:
    {
      home.stateVersion = "26.05";
    };

  networking.hostName = "smt-pc";
  networking.hostId = "255e8a93";
  networking.hosts = {
    "127.0.0.1" = [ "smt-pc" ];
  };

  installation = {
    unstables =
      {
        from,
        unstable,
        master,
        copy-of,
        ...
      }:
      {
        jetbrains.idea = from master;
        opencode = from master;
        opencode-desktop = from master;

        wrapOBS = from unstable;
        obs-studio-plugins = from unstable;

        unstable = copy-of unstable;
      };

    features = with feature-definitions; [
      GUI
      wayland
      EFI
      HiDPI

      gaming

      dev.all
      android
    ];

    package-sets = [
      "system"
      "system/fonts"
      "system/plymouth"
      "system/boot/grub"

      "server/sshd"

      "runtime/docker"
      "runtime/jvm"

      "cli"
      "dev"

      "gui/setup/base"
      "gui/setup/sddm"
      "gui/setup/hyprland"

      "gui/apps/gaming"

      "user-preferences/system"
    ];

    home-manager = {
      enabled = true;

      # force management of zshrc and stuff through home-manager
      programs.zsh.enable = true;

      programs.git.enable = true; # force management of git config through home-manager
      programs.git.settings.user = {
        name = "Kirill Saksin";
        email = "smt@saksmt.dev";
      };

      installation = {
        package-sets = [
          "gui/apps/base"
          "gui/apps/dev"
          "gui/apps/im"
          # "gui/apps/gaming" it should've been here, but alas...
          "gui/apps/media-editing"
          "gui/apps/players-wayland"
          "gui/apps/streaming"

          "gui/themes"
          "gui/window-managers/hyprland"

          "user-preferences"

          "dev/ai"
        ];
        features = installation.features;
      };

      imports = [
        (
          { config, ... }:
          let
            preconfigured = config.opencode.agents;
          in
          {
            #            opencode.config-management.enable = false;
            #            opencode.plugins.interpreters.enable = false;
            #            opencode.plugins.plannotator.enable = false;
            opencode.plugins.ban-subagent-model-switch.allow-list = [
              {
                master = "orchestrate";
                slave = "implementer";
                allowed-models = [ "opencode/big-pickle" "opencode-go/mimo-v2.6-pro" "opencode-go/mimo-v2.6-flash" ];
              }

              {
                master = "brainstorm";
                slave = "research";
                allowed-models = [ "opencode-go/kimi-k3" "opencode-go/kimi-k3.1-pro" ];
              }
            ];
            opencode.confd."001-opencode-go/agent-models" = {
              providers.opencode-go.models = {
                "deepseek-v4-pro".variants = [
                  {
                    id = "brainstorm";
                    settings.reasoningEffort = "high";
                    body.temperature = preconfigured.brainstorm.meta.temperature;
                  }
                  {
                    id = "decompose";
                    settings.reasoningEffort = "high";
                    body.temperature = preconfigured.decompose.meta.temperature;
                  }
                  {
                    id = "researcher";
                    settings.reasoningEffort = "high";
                    body.temperature = preconfigured.researcher.meta.temperature;
                  }
                ];
                "glm-5.3-flash".variants = [
                  {
                    id = "orchestrate";
                    settings.reasoningEffort = "low";
                    body.temperature = preconfigured.orchestrate.meta.temperature;
                  }
                  {
                    id = "explore";
                    settings.reasoningEffort = "low";
                    body.temperature = 0.1;
                  }
                ];
                "mimo-v2.6-pro".variants = [
                  {
                    id = "implementer";
                    body.temperature = preconfigured.implementer.meta.temperature;
                  }
                ];
                "mimo-v2.6-flash".variants = [
                  {
                    id = "implementer-flash";
                    body.temperature = preconfigured.implementer-flash.meta.temperature;
                  }
                ];
                "glm-5.3".variants = [
                  {
                    id = "reviewer";
                    body.temperature = preconfigured.reviewer.meta.temperature;
                    settings.reasoningEffort = "high";
                  }
                ];
              };
              agents = {
                brainstorm.model = "opencode-go/deepseek-v4-pro#brainstorm";
                decompose.model = "opencode-go/deepseek-v4-pro#decompose";
                orchestrate.model = "opencode-go/glm-5.3-flash#orchestrate";

                implementer.model = "opencode-go/mimo-v2.6-pro#implementer";
                implementer-flash.model = "opencode-go/mimo-v2.6-flash#implementer-flash";
                reviewer.model = "opencode-go/glm-5.3#reviewer";
                researcher.model = "opencode-go/deepseek-v4-pro#researcher";
                explore.model = "opencode-go/glm-5.3-flash#explore";
              };
            };
          }
        )
      ];
    };
  };
}
