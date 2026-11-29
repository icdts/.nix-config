{
  config,
  lib,
  ...
}:
let
  cfg = config.custom.ddns;

  secretNames = lib.unique (
    lib.concatMap (r: [
      r.apiKeySecret
      r.apiSecretSecret
    ]) cfg.records
  );

  recordToSetting =
    r:
    {
      provider = r.provider;
      domain = if r.host == "@" then r.domain else "${r.host}.${r.domain}";
      api_key = config.sops.placeholder.${r.apiKeySecret};
      api_secret = config.sops.placeholder.${r.apiSecretSecret};
      ip_version = r.ipVersion;
    }
    // lib.optionalAttrs (r.ttl != null) {
      inherit (r) ttl;
    };
in
{
  options.custom.ddns = {
    enable = lib.mkEnableOption "Dynamic DNS updater service";

    period = lib.mkOption {
      type = lib.types.str;
      default = "5m";
      description = "How often ddns-updater checks for public IP changes.";
    };

    listeningAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:8000";
      description = "Listen address for the ddns-updater status web UI.";
    };

    records = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            provider = lib.mkOption {
              type = lib.types.enum [ "spaceship" ];
              default = "spaceship";
              description = "DNS provider name for ddns-updater.";
            };

            domain = lib.mkOption {
              type = lib.types.str;
              description = "Base DNS zone domain, e.g. oijfa.com.";
            };

            host = lib.mkOption {
              type = lib.types.str;
              default = "@";
              description = "Record host/subdomain within the zone (use \"@\" for the zone apex).";
            };

            ipVersion = lib.mkOption {
              type = lib.types.enum [
                "ipv4"
                "ipv6"
                "ipv4 or ipv6"
              ];
              default = "ipv4";
              description = "IP version(s) to update for this record.";
            };

            ttl = lib.mkOption {
              type = lib.types.nullOr (lib.types.ints.between 60 3600);
              default = 1800;
              description = "Record TTL in seconds (60-3600), or null for provider default.";
            };

            apiKeySecret = lib.mkOption {
              type = lib.types.str;
              description = "sops secret name containing the provider API key.";
            };

            apiSecretSecret = lib.mkOption {
              type = lib.types.str;
              description = "sops secret name containing the provider API secret.";
            };
          };
        }
      );
      default = [ ];
      description = "List of DNS records managed by ddns-updater.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.records != [ ];
        message = "custom.ddns.enable is true, but custom.ddns.records is empty.";
      }
    ];

    sops.secrets = lib.genAttrs secretNames (_: { });

    sops.templates."ddns-updater-config.json" = {
      content = builtins.toJSON {
        settings = map recordToSetting cfg.records;
      };
      mode = "0400";
    };

    services.ddns-updater = {
      enable = true;
      environment = {
        PERIOD = cfg.period;
        LISTENING_ADDRESS = cfg.listeningAddress;
        CONFIG_FILEPATH = "/run/credentials/ddns-updater.service/config.json";
      };
    };

    systemd.services.ddns-updater.serviceConfig.LoadCredential =
      "config.json:${config.sops.templates."ddns-updater-config.json".path}";
  };
}
