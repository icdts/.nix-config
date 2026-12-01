{
  config,
  lib,
  ...
}:
let
  cfg = config.custom.reverse-proxy;
  usedAcmeCerts = lib.unique (map (s: s.acmeCert) (lib.attrValues cfg.sites));
in
{
  options.custom.reverse-proxy = {
    enable = lib.mkEnableOption "Nginx HTTPS reverse proxy using ACME certificates";

    sites = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            upstream = lib.mkOption {
              type = lib.types.str;
              description = "Upstream base URL to proxy to, e.g. https://192.168.1.4.";
            };

            acmeCert = lib.mkOption {
              type = lib.types.str;
              description = "Name of the security.acme.certs entry providing TLS certificates.";
            };

            websockets = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Enable WebSocket proxying.";
            };

            insecureUpstreamTls = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Skip TLS certificate verification against an HTTPS upstream (e.g. self-signed device UI).";
            };

            maxBodySize = lib.mkOption {
              type = lib.types.str;
              default = "0";
              description = "nginx client_max_body_size value (\"0\" disables limit).";
            };
          };
        }
      );
      default = { };
      description = "Virtual hosts proxied over HTTPS.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.sites != { };
        message = "custom.reverse-proxy.enable is true, but custom.reverse-proxy.sites is empty.";
      }
    ];

    networking.firewall.allowedTCPPorts = [
      80
      443
    ];

    users.users.nginx.extraGroups = [ "acme" ];

    security.acme.certs = lib.genAttrs usedAcmeCerts (_: {
      reloadServices = [ "nginx.service" ];
    });

    services.nginx = {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      recommendedOptimisation = true;
      recommendedGzipSettings = true;

      virtualHosts = lib.mapAttrs (_: site: {
        forceSSL = true;
        useACMEHost = site.acmeCert;
        locations."/" = {
          proxyPass = site.upstream;
          proxyWebsockets = site.websockets;
          extraConfig = lib.concatStringsSep "\n" (
            [
              "proxy_buffering off;"
              "client_max_body_size ${site.maxBodySize};"
            ]
            ++ lib.optional site.insecureUpstreamTls "proxy_ssl_verify off;"
          );
        };
      }) cfg.sites;
    };
  };
}
