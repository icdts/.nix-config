{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.acme;

  secretNames = lib.unique (
    lib.concatMap (c: [
      c.apiKeySecret
      c.apiSecretSecret
    ]) (lib.attrValues cfg.certs)
  );

  renderTargetPush =
    certName: t:
    let
      sshTarget = lib.escapeShellArg "${t.user}@${t.host}";
      remoteDir =
        if t.remoteDir != null then t.remoteDir else "/var/lib/acme-sync/${certName}";
      remoteDirArg = lib.escapeShellArg remoteDir;
      pushBody =
        if t.type == "edgerouter" then
          ''
            $SSH ${sshTarget} "sudo tee /config/auth/server.pem >/dev/null && sudo chown root:root /config/auth/server.pem && sudo chmod 600 /config/auth/server.pem" < "$CERT_DIR/full.pem"
            $SSH ${sshTarget} "sudo tee /config/auth/ca.pem >/dev/null && sudo chown root:root /config/auth/ca.pem && sudo chmod 644 /config/auth/ca.pem" < "$CERT_DIR/chain.pem"
            $SSH ${sshTarget} "sudo systemctl restart lighttpd"
          ''
        else if t.type == "nginx" then
          ''
            $SSH ${sshTarget} "sudo install -d -m 0750 -o root -g nginx ${remoteDirArg}"
            $SSH ${sshTarget} "sudo tee ${remoteDirArg}/fullchain.pem >/dev/null && sudo chown root:nginx ${remoteDirArg}/fullchain.pem && sudo chmod 644 ${remoteDirArg}/fullchain.pem" < "$CERT_DIR/fullchain.pem"
            $SSH ${sshTarget} "sudo tee ${remoteDirArg}/key.pem >/dev/null && sudo chown root:nginx ${remoteDirArg}/key.pem && sudo chmod 640 ${remoteDirArg}/key.pem" < "$CERT_DIR/key.pem"
            $SSH ${sshTarget} "sudo systemctl reload-or-restart nginx"
          ''
        else
          ''
            $SSH ${sshTarget} "tee /data/unifi-core/config/unifi-core.crt >/dev/null && chown root:root /data/unifi-core/config/unifi-core.crt && chmod 644 /data/unifi-core/config/unifi-core.crt" < "$CERT_DIR/fullchain.pem"
            $SSH ${sshTarget} "tee /data/unifi-core/config/unifi-core.key >/dev/null && chown root:root /data/unifi-core/config/unifi-core.key && chmod 600 /data/unifi-core/config/unifi-core.key" < "$CERT_DIR/key.pem"
            $SSH ${sshTarget} "systemctl restart unifi-core"
          '';
    in
    ''
      echo "Deploying ${certName} (${t.type}) -> ${t.user}@${t.host}..."
      if ! (
        set -e
        ${pushBody}
      ); then
        echo "Failed to deploy ${certName} to ${t.user}@${t.host}" >&2
        failed=1
      fi
    '';

  mkDeployScript =
    certName: c:
    let
      knownHostsFile = pkgs.writeText "acme-deploy-${certName}-known-hosts" (
        lib.concatMapStringsSep "\n" (t: "${t.host} ${t.hostKey}") c.deployTargets + "\n"
      );
    in
    pkgs.writeShellScriptBin "acme-deploy-${certName}" ''
      set -uo pipefail
      export HOME=/tmp

      CERT_DIR="/var/lib/acme/${certName}"
      SSH="${pkgs.openssh}/bin/ssh -i ${lib.escapeShellArg cfg.deployKeyFile} -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=yes -o UserKnownHostsFile=${knownHostsFile} -o GlobalKnownHostsFile=/dev/null"
      failed=0

      ${lib.concatMapStringsSep "\n" (renderTargetPush certName) c.deployTargets}

      exit "$failed"
    '';

  deployScripts = lib.mapAttrs (
    certName: c: lib.optionalAttrs (c.deployTargets != [ ]) { script = mkDeployScript certName c; }
  ) cfg.certs;
in
{
  options.custom.acme = {
    enable = lib.mkEnableOption "Automated Let's Encrypt ACME certificates via DNS-01";

    email = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional contact email for the ACME account.";
    };

    deployKeyFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/acme-deploy/id_ed25519";
      description = "Path to the SSH private key used to push renewed certificates to targets.";
    };

    certs = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              domain = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Primary domain for this certificate.";
              };

              extraDomainNames = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Additional SAN domains (e.g. wildcard *.example.com).";
              };

              dnsProvider = lib.mkOption {
                type = lib.types.enum [ "spaceship" ];
                default = "spaceship";
                description = "lego DNS-01 provider name.";
              };

              keyType = lib.mkOption {
                type = lib.types.str;
                default = "ec256";
                description = "Certificate key type passed to lego (e.g. ec256, rsa2048).";
              };

              apiKeySecret = lib.mkOption {
                type = lib.types.str;
                description = "sops secret name containing the DNS provider API key.";
              };

              apiSecretSecret = lib.mkOption {
                type = lib.types.str;
                description = "sops secret name containing the DNS provider API secret.";
              };

              group = lib.mkOption {
                type = lib.types.str;
                default = "acme";
                description = "Group granted read access to the generated certificate files.";
              };

              deployTargets = lib.mkOption {
                type = lib.types.listOf (
                  lib.types.submodule {
                    options = {
                      type = lib.mkOption {
                        type = lib.types.enum [
                          "edgerouter"
                          "nginx"
                          "unifi-os"
                        ];
                        description = "Target device/service type determining cert layout and reload command.";
                      };

                      host = lib.mkOption {
                        type = lib.types.str;
                        description = "Target IP or hostname.";
                      };

                      user = lib.mkOption {
                        type = lib.types.str;
                        description = "SSH user on the target host.";
                      };

                      hostKey = lib.mkOption {
                        type = lib.types.str;
                        description = "SSH public host key (e.g. 'ssh-ed25519 AAAA...') for strict host verification.";
                      };

                      remoteDir = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "Destination directory on nginx targets (defaults to /var/lib/acme-sync/<cert>).";
                      };
                    };
                  }
                );
                default = [ ];
                description = "Remote targets to push renewed certificates to over SSH.";
              };

              postRun = lib.mkOption {
                type = lib.types.lines;
                default = "";
                description = "Shell commands to run after certificate renewal.";
              };
            };
          }
        )
      );
      default = { };
      description = "ACME certificates to manage via security.acme.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.certs != { };
        message = "custom.acme.enable is true, but custom.acme.certs is empty.";
      }
    ];

    sops.secrets = lib.genAttrs secretNames (_: { });

    environment.systemPackages = lib.mapAttrsToList (_: v: v.script) (
      lib.filterAttrs (_: v: v ? script) deployScripts
    );

    security.acme = {
      acceptTerms = true;
      defaults.email = cfg.email;
      certs = lib.mapAttrs (
        certName: c:
        let
          deployPostRun = lib.optionalString (deployScripts.${certName} ? script) ''
            ${lib.getExe deployScripts.${certName}.script} || true
          '';
        in
        {
          inherit (c)
            domain
            extraDomainNames
            dnsProvider
            keyType
            group
            ;
          postRun = lib.concatStringsSep "\n" (
            lib.filter (s: s != "") [
              deployPostRun
              c.postRun
            ]
          );
          credentialFiles = {
            SPACESHIP_API_KEY_FILE = config.sops.secrets.${c.apiKeySecret}.path;
            SPACESHIP_API_SECRET_FILE = config.sops.secrets.${c.apiSecretSecret}.path;
          };
        }
      ) cfg.certs;
    };
  };
}
