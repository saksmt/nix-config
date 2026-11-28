{
  imports = [ (import ./nix-cache.module.nix) ];
  simple-store-caching.client.enable = true;
}
