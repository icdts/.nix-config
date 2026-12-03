{ config, lib, pkgs, ... }:
let
  cfg = config.custom.steam;
  holo-realtek-firmware-toggles = pkgs.callPackage ../../pkgs/holo-realtek-firmware-toggles { };

  steamFrameLowLatencyDispatcher = pkgs.writeShellScript "90-steam-frame-low-latency" ''
    set -euo pipefail
    iface="''${1:-}"
    action="''${2:-}"

    case "$action" in
      up|down) ;;
      *) exit 0 ;;
    esac

    is_steam_frame=0
    if [ "''${CONNECTION_ID:-}" = "Steam Frame Wireless Adapter" ]; then
      is_steam_frame=1
    elif [ -n "$iface" ] && [ -d "/sys/class/net/$iface" ]; then
      props="$(${pkgs.systemd}/bin/udevadm info -q property -p "/sys/class/net/$iface" 2>/dev/null || true)"
      if echo "$props" | ${pkgs.gnugrep}/bin/grep -q '^ID_VENDOR_ID=28de$' && \
         echo "$props" | ${pkgs.gnugrep}/bin/grep -q '^ID_MODEL_ID=2432$'; then
        is_steam_frame=1
      fi
    fi

    if [ "$is_steam_frame" -ne 1 ]; then
      exit 0
    fi

    helper="${holo-realtek-firmware-toggles}/bin/holo-polkit-helpers/holo-realtek-firmware-toggles"
    if [ "$action" = "up" ]; then
      ${pkgs.util-linux}/bin/logger -t steam-frame-low-latency "Enabling low-latency mode on $iface"
      exec "$helper" set-low-latency-mode on
    else
      ${pkgs.util-linux}/bin/logger -t steam-frame-low-latency "Disabling low-latency mode on $iface"
      exec "$helper" set-low-latency-mode off
    fi
  '';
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
    environment.systemPackages = [ holo-realtek-firmware-toggles ];

    # Toggle Realtek rtw89 low-latency firmware mode automatically when the
    # Steam Frame wireless adapter (28de:2432) connects or disconnects.
    networking.networkmanager.dispatcherScripts = [
      {
        type = "basic";
        source = steamFrameLowLatencyDispatcher;
      }
    ];

    # Enables the Wi-Fi regulatory database for the kernel
    hardware.wirelessRegulatoryDatabase = true;

    # Disable rtw89 & NetworkManager Wi-Fi powersave to prevent beacon loss / handshake timeouts on the 6 GHz Steam Frame dongle
    boot.extraModprobeConfig = ''
      options rtw89_core disable_ps_mode=y
    '';
    # holo-realtek-firmware-toggles requires /sys/kernel/debug/ieee80211/phy*/rtw89
    # to toggle Steam Frame dongle low-latency mode (HW_SCAN, INACTIVE_PS, static_pd_th),
    # which is disabled in the stock NixOS kernel (CONFIG_RTW89_DEBUGFS is not set).
    # Note: this forces a local kernel rebuild on kernel updates; remove once
    # RTW89_DEBUGFS=y is enabled upstream (e.g., via Jovian-NixOS or nixpkgs).
    boot.kernelPatches = [
      {
        name = "rtw89-debugfs";
        patch = null;
        structuredExtraConfig = {
          RTW89_DEBUGFS = lib.kernel.yes;
        };
      }
    ];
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
