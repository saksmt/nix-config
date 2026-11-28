# shared simple nix store cache

For advanced and more unopinionated usage ignore this directory and use `package-sets/system/nix-cache.module.nix` + `package-sets/server/nix-cache.module.nix`

# On server

Run `store-cache/server-init` (as root) from repo root and pass path to exclusive cache config nix file as an argument (don't forget to include that file later)

Enable corresponding cache module (`package-sets/server/nix-cache.nix`) and rebuild the system

# On clients

MUST BE RUN ONLY AFTER SERVER IS INITIALIZED.

`SIGNING_KEY_PREFIX` with value matching the one from server must be passed if default value was modified.

On each client run `store-cache/register-client server-user@server-host cache.nix` from sudo capable user with ssh access to server. Don't forget to include output file (the one from second argument)

Enable corresponding cache module (`package-sets/system/nix-cache.nix`)
