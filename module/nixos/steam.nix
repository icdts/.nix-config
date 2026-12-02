{ config, lib, ... }:
let
  cfg = config.custom.steam;
in
{
  options.custom.steam.enable = lib.mkEnableOption "enable steam";
  config = lib.mkIf cfg.enable {
    programs = {
      steam = {
        enable = true;
        remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
        dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
      };
    };
    hardware.steam-hardware.enable = true;

    # Enables the Wi-Fi regulatory database for the kernel
    hardware.wirelessRegulatoryDatabase = true;

    # Disable rtw89 & NetworkManager Wi-Fi powersave to prevent beacon loss / handshake timeouts on the 6 GHz Steam Frame dongle
    boot.extraModprobeConfig = ''
      options rtw89_core disable_ps_mode=y
    '';
    networking.networkmanager.wifi.powersave = false;

    # Give the Valve Steam Frame 6 GHz wireless dongle (28de:2432) a consistent interface name across hosts/ports and trust it in the firewall
    systemd.network.links."10-steamframe" = {
      matchConfig.Property = "ID_VENDOR_ID=28de ID_MODEL_ID=2432";
      linkConfig.Name = "steamframe0";
    };
    networking.firewall.trustedInterfaces = [ "steamframe0" ];

    # Open firewall ports for Steam Frame and VR streaming
    networking.firewall.allowedTCPPorts = [ 27036 27037 ];
    networking.firewall.allowedUDPPorts = [ 27031 27036 10400 10401 ];
  };
}
