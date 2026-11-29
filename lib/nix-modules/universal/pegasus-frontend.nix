{ pkgs, lib, config, ... }: {
  options.programs.pegasus-frontend = {
    enable = lib.mkEnableOption "Pegasus frontend";
    package = lib.mkPackageOption pkgs "pegasus-frontend" { };
  };

  config.install.packages = lib.mkIf config.programs.pegasus-frontend.enable [
    config.programs.pegasus-frontend.package
  ];
}
