{
  config,
  pkgs,
  inputs,
  lib,
  ...
}:
let
  name = "infra";
in
{
  networking = {
    hostName = name;
    firewall.allowedTCPPorts = [ 22 ];
    useNetworkd = true;
    networkmanager.enable = lib.mkForce false;
  };
  custom.home-wifi.enable = false;

  systemd.network.enable = true;

  systemd.network.networks."10-wired" = {
    matchConfig.Name = "end0";
    networkConfig = {
      DHCP = "yes";
      IPv6PrivacyExtensions = "kernel";
    };
  };

  zramSwap.enable = true;

  custom.ddns = {
    enable = true;
    records = [
      {
        provider = "spaceship";
        domain = "oijfa.com";
        host = "rnolz";
        ipVersion = "ipv4";
        ttl = 1800;
        apiKeySecret = "spaceship.apikey";
        apiSecretSecret = "spaceship.rnolzdns";
      }
    ];
  };

  custom.acme = {
    enable = true;
    certs."rnolz.oijfa.com" = {
      domain = "*.rnolz.oijfa.com";
      keyType = "ec256";
      apiKeySecret = "spaceship.apikey";
      apiSecretSecret = "spaceship.rnolzdns";
      deployTargets = [
        {
          type = "edgerouter";
          host = "192.168.1.1";
          user = "ubnt";
          hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIII37tdo9tG6RpbG9WKMhT+KgtD8Ka4ncXDnp+YrUbqP";
        }
        {
          type = "nginx";
          host = "192.168.1.2";
          user = "rn";
          hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHnWxjLEFeCpPp6jyyRO1Hj83hARJM/pBMuT3R1X+Vw1";
        }
        {
          type = "unifi-os";
          host = "192.168.1.4";
          user = "root";
          hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII4NrMvf6zpcP/knyX3Nhwaz1J5HVM+rJxqGw70INssF";
        }
      ];
    };
  };

  boot.supportedFilesystems = lib.mkForce [
    "ext4"
    "vfat"
  ];

  imports = [
    (inputs.nixpkgs + "/nixos/modules/installer/sd-card/sd-image-aarch64.nix")
  ];

  sdImage.compressImage = false;
}
