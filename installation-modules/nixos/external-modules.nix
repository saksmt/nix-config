{
  catppuccin,
  awesome-iwm,
  nix-index-database,
  custom-nix-modules,
  steam-config,
  ...
}:
{
  process-recipe = _: {
    modules = [
      catppuccin.nixosModules.catppuccin
      awesome-iwm.nixosModules.awesome-iwm
      nix-index-database.nixosModules.default
      steam-config.nixosModules.default
      custom-nix-modules.nixosModules.default

      ./nixos-modules
    ];
  };
}
