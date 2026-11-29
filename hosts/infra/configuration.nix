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
      extraDomainNames = [ "*.rnolz.oijfa.com" ];
      keyType = "ec256";
      apiKeySecret = "spaceship.apikey";
      apiSecretSecret = "spaceship.rnolzdns";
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
