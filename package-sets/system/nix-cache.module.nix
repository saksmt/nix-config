{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.simple-store-caching.client;

  absolutePath = lib.types.pathWith {
    inStore = false;
    absolute = true;
  };
  # dirty hack with pathExists to hide dirty reading on test builds
  readPubKey = path: if builtins.pathExists path then lib.trim (builtins.readFile path) else "<MISSING>";

  uploadHook = pkgs.writeShellScript "simple-store-cache-upload" ''
    set -eu
    set -f

    # 1. Fast local filters (runs in milliseconds, before touching the network)
    if ${pkgs.gnugrep}/bin/grep -q '("allowSubstitutes","")' "$DRV_PATH"; then
      exit 0
    fi
    if ${pkgs.gnugrep}/bin/grep -q '("preferLocalBuild","1")' "$DRV_PATH"; then
      exit 0
    fi
    # explicit marker filtering
    if ${pkgs.gnugrep}/bin/grep -q '("skipCacheUpload","1")' "$DRV_PATH"; then
      exit 0
    fi

    ${lib.optionalString (cfg.upload.min-bytes > 0) ''
      total_size=$(${pkgs.nix}/bin/nix-store --query --size $OUT_PATHS | ${pkgs.gawk}/bin/awk '{s+=$1} END {print s+0}')
      if [ "$total_size" -lt ${toString cfg.upload.min-bytes} ]; then
        exit 0
      fi
    ''}

    # 2. Fast TCP reachability check on the SSH port (e.g. 0.5s)
    if ! ${pkgs.coreutils}/bin/timeout ${toString cfg.upload.probe-timeout} \
      ${pkgs.bash}/bin/bash -c "exec 3<>/dev/tcp/${cfg.remote.host}/${toString cfg.remote.ssh-port}" 2>/dev/null; then
      exit 0
    fi

    # 3. Synchronous upload (|| true ensures a mid-transfer drop never fails a local build)
    export NIX_SSHOPTS="-i ${cfg.upload.ssh-private-key-path} -p ${toString cfg.remote.ssh-port} -o ConnectTimeout=${toString cfg.upload.connect-timeout} -o BatchMode=yes -o StrictHostKeyChecking=accept-new"

    ${pkgs.nix}/bin/nix copy \
      --extra-experimental-features nix-command \
      --to "ssh-ng://${cfg.remote.upload-user}@${cfg.remote.host}" \
      --substitute-on-destination \
      $OUT_PATHS || true
  '';
in
{
  options.simple-store-caching.client = {
    enable = lib.mkEnableOption "Nix binary cache client";

    remote = {
      host = lib.mkOption {
        type = lib.types.str;
        example = "192.168.1.10";
        description = "LAN IP or hostname of the cache server.";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 6492; # N-I-X-C on T9
        description = "TCP port of the server's Harmonia cache.";
      };

      ssh-port = lib.mkOption {
        type = lib.types.port;
        default = 22;
        description = "SSH port on the cache server for ssh-ng uploads.";
      };

      upload-user = lib.mkOption {
        type = lib.types.str;
        default = "nix-cache";
        description = "Unprivileged upload user on the cache server.";
      };

      signing-pub-key-path = lib.mkOption {
        type = absolutePath;
        default = "/etc/simple-store-caching/server-signing-key.pub";
        description = "Absolute path to the server's Harmonia public signing key (read at eval time).";
      };
    };

    connect-timeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 3;
      description = "HTTP substitute connect timeout in seconds (avoids hanging when off-LAN).";
    };

    upload = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to sign local builds and push them to the cache server.";
      };

      probe-timeout = lib.mkOption {
        type = lib.types.str;
        default = "0.5";
        description = "TCP reachability probe timeout in seconds before attempting an upload.";
      };

      ssh-private-key-path = lib.mkOption {
        type = absolutePath;
        default = "/etc/simple-store-caching/client-upload-key";
        description = "Absolute runtime path to the SSH private key for uploads (never read at eval time).";
      };

      signing-private-key-path = lib.mkOption {
        type = absolutePath;
        default = "/etc/simple-store-caching/client-signing-key";
        description = "Absolute runtime path to this client's Nix signing private key (never read at eval time).";
      };

      min-bytes = lib.mkOption {
        type = lib.types.ints.unsigned;
        default = 1 * 1024 * 1024;
        description = "Skip uploading build outputs smaller than this size (in bytes).";
      };

      connect-timeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 2;
        description = "SSH connect timeout in seconds for background uploads.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    nix.settings = {
      extra-substituters = [ "http://${cfg.remote.host}:${toString cfg.remote.port}" ];
      extra-trusted-public-keys = [ (readPubKey cfg.remote.signing-pub-key-path) ];
      connect-timeout = cfg.connect-timeout;
      fallback = true;
    }
    // lib.optionalAttrs cfg.upload.enable {
      secret-key-files = [ cfg.upload.signing-private-key-path ];
      post-build-hook = "${uploadHook}";
    };
  };
}
