{
  config,
  lib,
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
in
{
  options.custom.acme = {
    enable = lib.mkEnableOption "Automated Let's Encrypt ACME certificates via DNS-01";

    email = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional contact email for the ACME account.";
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

    security.acme = {
      acceptTerms = true;
      defaults.email = cfg.email;
      certs = lib.mapAttrs (_: c: {
        inherit (c)
          domain
          extraDomainNames
          dnsProvider
          keyType
          group
          postRun
          ;
        credentialFiles = {
          SPACESHIP_API_KEY_FILE = config.sops.secrets.${c.apiKeySecret}.path;
          SPACESHIP_API_SECRET_FILE = config.sops.secrets.${c.apiSecretSecret}.path;
        };
      }) cfg.certs;
    };
  };
}
