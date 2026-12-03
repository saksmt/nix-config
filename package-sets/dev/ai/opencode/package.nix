{
  pkgs,
  features,
  lib,
  flake-inputs,
  ...
}:
with features;
{
  module-for = [
    "hm"
  ];

  install.packages = lib.lists.optionals dev.common.isEnabled (
    let
      # not using overlay to allow "follows" to work as expected
      opencodePkgs = flake-inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system};
      opencodeNodeModulesHash = "sha256-YCDe0/lyi7o1Scvm8FP9K5iXJnou3L0k6mzj7GKTREk=";
      # issue: https://github.com/anomalyco/opencode/issues/49063
      opencode = opencodePkgs.opencode.overrideAttrs (old: {
        node_modules = old.node_modules.overrideAttrs {
          outputHash = opencodeNodeModulesHash;
        };
        preBuild = (old.preBuild or "") + ''
          echo
        '';
      });

      opencodeConfd = "~/.config/opencode/conf.d";
      # using ".generated" suffix to avoid accidentally overwriting user configuration
      # configuration is setup via hm through symlink - that will warn about overwriting
      # on install
      opencodeConfigFile = "~/.config/opencode/opencode.generated.json";
      opencodeConfDWrapFlags = [
        /*nixfmt:disable*/
        "--run" "${pkgs.json-confd}/bin/json-confd ${opencodeConfd} ${opencodeConfigFile} || exit 1"
        # Disabling project-local config loading for security reasons.
        # Was - "by default", now - "period". In opencode 2 there's no effective way to untrust all, but trust some.
        # Reason: config may contain ANY commands and ANY javascript plugins!
        "--set" "OPENCODE_DISABLE_PROJECT_CONFIG" "true"
        "--set" "OPENCODE_CONFIG_PROJECT_DISABLE" "true"
        /*nixfmt:enable*/
      ];
      opencodeConfDWrapper =
        pkg:
        pkgs.symlinkJoin {
          name = "${pkg.pname or pkg.name}-wrapped";
          paths = [ pkg ];
          # makeBinaryWrapper does not support --run
          nativeBuildInputs = [ pkgs.makeWrapper ];
          inherit (pkg) meta version;

          postBuild = ''
            for bin in "$out"/bin/*; do
              if [ -f "$bin" ] && [ -x "$bin" ]; then
                wrapProgram "$bin" ${builtins.concatStringsSep " " (builtins.map lib.escapeShellArg opencodeConfDWrapFlags)}
              fi
            done

            if [ -d "$out/share/applications" ]; then
              rm -rf "$out/share/applications"
              cp -r "${pkg}/share/applications" "$out/share/applications"
              chmod -R +w "$out/share/applications"
              substituteInPlace "$out"/share/applications/*.desktop \
                --replace-quiet "${pkg}/bin/" "$out/bin/"
            fi
          '';
        };
      #        withOpencodeConfd =
      #          packages-to-wrap:
      #          runCommand "opencode-configured" { } ''
      #            mkdir -p $out/bin
      #
      #            { ${
      #              builtins.concatStringsSep "; " (builtins.map (pkg: "readlink -f ${pkg}/bin/* ") packages-to-wrap)
      #            }
      #            } | while IFS= read -r app; do
      #              bin="$out/bin/''${app##*/}"
      #              cat <<EOF | sed -E 's/\s+[|](\ |$)//g' > $bin
      #                | #!/usr/bin/env bash
      #                |
      #                | ${json-confd}/bin/json-confd ${opencodeConfd} ${opencodeConfigFile} \\
      #                |   || exit 1
      #                | # forwarding to the original app
      #                |
      #                | # Disabling project-local config loading for security reasons by default
      #                | # Explicit trust is required
      #                | # Reason: config may contain ANY commands and ANY javascript plugins!
      #                |
      #                | disable_project_conf="true"
      #                | if [[ "\$TRUST_PROJECT" == "true" || "\$OPENCODE_DISABLE_PROJECT_CONFIG" == "false" || "\$OPENCODE_CONFIG_PROJECT_DISABLE" == "false" ]]; then
      #                |   disable_project_conf="false"
      #                | fi
      #                |
      #                | export OPENCODE_DISABLE_PROJECT_CONFIG="\$disable_project_conf"
      #                | export OPENCODE_CONFIG_PROJECT_DISABLE="\$disable_project_conf"
      #                | export OPENCODE_EXPERIMENTAL_LSP_TOOL="true"
      #                |
      #                | exec $app "\''${@}"
      #            EOF
      #              chmod +x $bin
      #
      #            done
      #          '';
    in
    [
      (opencodeConfDWrapper opencode)
    ]
    ++ (lib.lists.optional GUI.isEnabled (
      let
        opencode-desktop =
          (opencodePkgs.opencode-desktop.override {
            inherit opencode;
          }).overrideAttrs
            (old: {
              preBuild = (old.preBuild or "") + ''
                cli_package=$(cd packages/desktop; bun -e 'import { getCurrentCli } from "./script/utils.ts"; console.log(getCurrentCli().package.replace("@opencode/", ""))')

                mkdir "packages/cli/dist/''${cli_package}/bin" -p
                echo "{ \"version\": \"$OPENCODE_VERSION\" }" > "packages/cli/dist/''${cli_package}/package.json"
                cp ${lib.getExe opencode} "packages/cli/dist/''${cli_package}/bin"
              '';
            });
      in
      opencodeConfDWrapper (opencode-desktop)
    ))

  );
}
