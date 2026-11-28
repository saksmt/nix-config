{
  imports = [ (import ./nix-cache.module.nix) ];

  simple-store-caching.server.enable = true;
}