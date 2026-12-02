{ config, lib, pkgs, ... }:

let
  cfg = config.custom.generate-cert;
  needsCaKey = cfg.enable || (cfg.certs != { });

  mkCertService = name: certCfg:
    let
      sans = lib.unique ([ certCfg.commonName ] ++ certCfg.san);
      sanLines = lib.imap1 (i: san:
        if builtins.match "^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$" san != null
        then "IP.${toString i} = ${san}"
        else "DNS.${toString i} = ${san}"
      ) sans;
      keyUsage =
        if certCfg.keyType == "rsa"
        then "critical, digitalSignature, keyEncipherment"
        else "critical, digitalSignature";
      opensslConf = pkgs.writeText "local-cert-${name}.cnf" ''
        [req]
        distinguished_name = dn
        req_extensions = v3_req
        prompt = no

        [dn]
        CN = ${certCfg.commonName}

        [v3_req]
        basicConstraints = critical, CA:FALSE
        keyUsage = ${keyUsage}
        extendedKeyUsage = serverAuth
        subjectAltName = @alt_names

        [alt_names]
        ${lib.concatStringsSep "\n" sanLines}
      '';
      specHash = builtins.hashString "sha256" (builtins.toJSON {
        inherit (certCfg) commonName keyType days;
        inherit sans;
        caCert = builtins.readFile cfg.caCertFile;
      });
      keyGenCmd =
        if certCfg.keyType == "rsa"
        then "${pkgs.openssl}/bin/openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out \"$tmp/key.pem\""
        else "${pkgs.openssl}/bin/openssl genpkey -algorithm ED25519 -out \"$tmp/key.pem\"";
    in
    {
      description = "Mint or renew local CA-signed certificate (${name})";
      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = "root";
        Group = "root";
      };
      script = ''
        set -euo pipefail
        dir=${lib.escapeShellArg certCfg.directory}
        cert="$dir/cert.pem"
        key="$dir/key.pem"
        hash_file="$dir/.spec-hash"
        expected_hash=${lib.escapeShellArg specHash}

        install -d -m 0755 -o ${lib.escapeShellArg certCfg.owner} -g ${lib.escapeShellArg certCfg.group} "$dir"

        needs_mint=0
        if [ ! -f "$cert" ] || [ ! -f "$key" ] || [ ! -f "$hash_file" ]; then
          needs_mint=1
        elif [ "$(cat "$hash_file")" != "$expected_hash" ]; then
          needs_mint=1
        elif ! ${pkgs.openssl}/bin/openssl x509 -checkend 2592000 -noout -in "$cert" >/dev/null 2>&1; then
          needs_mint=1
        elif ! ${pkgs.openssl}/bin/openssl verify -CAfile ${lib.escapeShellArg "${cfg.caCertFile}"} "$cert" >/dev/null 2>&1; then
          needs_mint=1
        fi

        if [ "$needs_mint" -eq 0 ]; then
          exit 0
        fi

        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        umask 077

        ${keyGenCmd}
        ${pkgs.openssl}/bin/openssl req -new -key "$tmp/key.pem" -out "$tmp/req.csr" -config ${opensslConf}
        ${pkgs.openssl}/bin/openssl x509 -req -in "$tmp/req.csr" \
          -CA ${lib.escapeShellArg "${cfg.caCertFile}"} \
          -CAkey ${lib.escapeShellArg "${cfg.caKeyFile}"} \
          -CAcreateserial -CAserial "$tmp/ca.srl" \
          -out "$tmp/cert.pem" \
          -days ${toString certCfg.days} \
          -sha256 \
          -extensions v3_req -extfile ${opensslConf}

        chmod 0600 "$tmp/key.pem"
        chmod 0644 "$tmp/cert.pem"
        chown ${lib.escapeShellArg "${certCfg.owner}:${certCfg.group}"} "$tmp/key.pem" "$tmp/cert.pem"

        mv "$tmp/key.pem" "$key"
        mv "$tmp/cert.pem" "$cert"
        printf '%s' "$expected_hash" > "$hash_file"
        chmod 0644 "$hash_file"
      '';
    };

  mkCertTimer = name: _: {
    description = "Periodic renewal check for local certificate (${name})";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "weekly";
      Persistent = true;
    };
  };
in
{
  options.custom.generate-cert = {
    enable = lib.mkEnableOption "the custom certificate generation script";

    caKeyFile = lib.mkOption {
      type = lib.types.either lib.types.path lib.types.str;
      default = config.sops.secrets."key.pem".path;
      description = "Path to the CA private key PEM file.";
    };

    caCertFile = lib.mkOption {
      type = lib.types.either lib.types.path lib.types.str;
      description = "Path to the CA public certificate PEM file.";
    };

    certs = lib.mkOption {
      default = { };
      description = "Declarative leaf certificates minted by root using the homelab CA.";
      type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
        options = {
          commonName = lib.mkOption {
            type = lib.types.str;
            description = "Certificate Common Name (CN).";
          };

          san = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Subject Alternative Names (DNS names or IPv4 addresses).";
          };

          keyType = lib.mkOption {
            type = lib.types.enum [ "ed25519" "rsa" ];
            default = "ed25519";
            description = "Leaf private key algorithm (rsa generates RSA 2048).";
          };

          days = lib.mkOption {
            type = lib.types.int;
            default = 397;
            description = "Certificate validity period in days.";
          };

          owner = lib.mkOption {
            type = lib.types.str;
            default = "root";
            description = "Owner of the generated certificate directory and files.";
          };

          group = lib.mkOption {
            type = lib.types.str;
            default = "root";
            description = "Group of the generated certificate directory and files.";
          };

          directory = lib.mkOption {
            type = lib.types.str;
            default = "/var/lib/local-certs/${name}";
            description = "Directory where cert.pem and key.pem will be placed.";
          };
        };
      }));
    };
  };

  config = lib.mkIf needsCaKey {
    sops.secrets."key.pem" = {
      owner = "root";
      group = "root";
      mode = "0400";
    };

    environment.systemPackages = lib.mkIf cfg.enable [
      (let
        template = builtins.readFile ./generate-cert.sh.in;

        scriptContent = builtins.replaceStrings
          [ "@shell@" "@openssl@" "@caKeyFile@" "@caCertFile@" ]
          [ pkgs.runtimeShell "${pkgs.openssl}" "${cfg.caKeyFile}" "${cfg.caCertFile}" ]
          template;

      in pkgs.writeShellScriptBin "generate-cert" scriptContent)
    ];

    systemd.services = lib.mapAttrs' (name: certCfg:
      lib.nameValuePair "local-cert-${name}" (mkCertService name certCfg)
    ) cfg.certs;

    systemd.timers = lib.mapAttrs' (name: certCfg:
      lib.nameValuePair "local-cert-${name}" (mkCertTimer name certCfg)
    ) cfg.certs;
  };
}
