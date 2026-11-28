{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.simple-store-caching.server;

  absolutePath = lib.types.pathWith {
    inStore = false;
    absolute = true;
  };
  readPubKey = path: lib.trim (builtins.readFile path);

  gcrootsDir = "/nix/var/nix/gcroots/simple-store-caching";

  pinScript = pkgs.writeShellScript "pin-client-cache" ''
    set -euo pipefail
    mkdir -p "${gcrootsDir}"

    # Remove expired roots first; registrationTime check below prevents re-pinning them
    ${pkgs.findutils}/bin/find "${gcrootsDir}" -type l -mtime +${toString cfg.ttl-days} -delete
    ${pkgs.findutils}/bin/find "${gcrootsDir}" -xtype l -delete

    ${pkgs.sqlite}/bin/sqlite3 -cmd ".timeout 5000" \
      "file:/nix/var/nix/db/db.sqlite?mode=ro" \
      "SELECT path FROM ValidPaths
       WHERE sigs LIKE '%${cfg.client-keys.signing-key-prefix}%'
         AND registrationTime >= unixepoch('now', '-${toString cfg.ttl-days} days');" \
    | while IFS= read -r p; do
        link="${gcrootsDir}/$(basename "$p")"
        if [ ! -L "$link" ]; then
          ln -s "$p" "$link"
        fi
      done
  '';
in
{
  options.simple-store-caching.server = {
    enable = lib.mkEnableOption "Nix binary cache server (Harmonia + restricted SSH push)";

    listen-address = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0";
      example = "192.168.1.10";
      description = "IP address to bind to.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 6492; # N-I-X-C on t9
      description = "TCP port for cache";
    };

    lan-interface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "enp5s0";
      description = "If set, opens `port` in the firewall strictly on this interface.";
    };

    upload-user = lib.mkOption {
      type = lib.types.str;
      default = "nix-cache";
      description = "Unprivileged system user for incoming ssh-ng uploads (never in trusted-users).";
    };

    server-signing-key-path = lib.mkOption {
      type = absolutePath;
      default = "/etc/simple-store-caching/server-signing-key";
      description = "Absolute runtime path to Harmonia's private signing key (never read at eval time).";
    };

    client-keys = {
      ssh = lib.mkOption {
        type = lib.types.listOf absolutePath;
        default = [ ];
        description = "Absolute paths to the client's SSH public key files.";
      };
      signature = lib.mkOption {
        type = lib.types.listOf absolutePath;
        default = [ ];
        description = "Absolute paths to the client's Nix signing public key files.";
      };
      signing-key-prefix = lib.mkOption {
        type = lib.types.strMatching "^[a-zA-Z0-9._-]+$";
        example = "homelab-client-";
        description = "Common prefix of all client Nix signing key names, used for GC root pinning.";
      };
    };

    ttl-days = lib.mkOption {
      type = lib.types.ints.positive;
      default = 30;
      description = "Days to keep client-pushed paths pinned before allowing garbage collection.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.harmonia.cache = {
      enable = true;
      signKeyPaths = [ cfg.server-signing-key-path ];
      settings = {
        bind = "${cfg.listen-address}:${toString cfg.port}";
        priority = 41; # Clients check cache.nixos.org (40) first
      };
    };

    networking.firewall = {
      interfaces = lib.mkIf (cfg.lan-interface != null) {
        ${cfg.lan-interface}.allowedTCPPorts = [ cfg.port ];
      };
      allowedTCPPorts = lib.mkIf (cfg.lan-interface == null) [ cfg.port ];
    };

    # Unprivileged upload user: omitted from trusted-users to enforce signatures & overwrite ban.
    # OpenSSH requires a valid login shell to execute forced commands.
    users.users.${cfg.upload-user} = {
      isSystemUser = true;
      group = cfg.upload-user;
      shell = pkgs.bash;
      openssh.authorizedKeys.keys = map (
        k: ''restrict,command="/run/current-system/sw/bin/nix-daemon --stdio" ${readPubKey k}''
      ) cfg.client-keys.ssh;
    };
    users.groups.${cfg.upload-user} = { };

    nix.settings.extra-trusted-public-keys = map readPubKey cfg.client-keys.signature;

    systemd.services.pin-client-cache = {
      description = "Pin client-pushed Nix store paths as GC roots";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pinScript}";
      };
    };

    systemd.timers.pin-client-cache = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*:0/15";
        Persistent = true;
      };
    };

    # Guarantee newly pushed paths are pinned before nix-gc runs
    systemd.services.nix-gc.serviceConfig.ExecStartPre = [ "+${pinScript}" ];
  };
}
