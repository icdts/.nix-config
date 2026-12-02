{ config, pkgs, ... }:
let
  orcaSlicerNvidia = pkgs.symlinkJoin {
    name = "orca-slicer-nvidia";
    paths = [ pkgs.orca-slicer ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/orca-slicer \
        --unset WAYLAND_DISPLAY \
        --set GDK_BACKEND x11 \
        --set __NV_PRIME_RENDER_OFFLOAD 1 \
        --set __NV_PRIME_RENDER_OFFLOAD_PROVIDER NVIDIA-G0 \
        --set __GLX_VENDOR_LIBRARY_NAME nvidia \
        --set __VK_LAYER_NV_optimus NVIDIA_only
    '';
    meta = pkgs.orca-slicer.meta;
  };
in
{
  networking.hostName = "rnl";

  hardware.graphics = {
    enable = true;
  };

  boot = {
    kernelParams = [
      "initcall_blacklist=acpi_cpufreq_init"
      "amd_pstate=passive"
      "resume_offset=157665280"
    ];
    kernelModules = [
      "amdgpu"
      "zenpower"
      "asus_wmi"
    ];
    extraModulePackages = [ config.boot.kernelPackages.zenpower ];
    binfmt.emulatedSystems = [ "aarch64-linux" ];
  };
  swapDevices = [ { device = "/swapfile"; } ];

  environment.systemPackages = with pkgs; [
    orcaSlicerNvidia
    # Headless llvmpipe OpenGL checkPhase tests segfault on this nixpkgs pin
    (openscad-unstable.overrideAttrs { doCheck = false; })
    moonlight-qt
    android-tools
    obsidian
  ];

  services.fstrim.enable = true; # ssd health

  hardware.bluetooth.enable = true; # enables support for Bluetooth

  programs.niri.enable = true;
  home-manager.users.rn = {
    custom.desktop.niri.enable = true;
    wayland.windowManager.niri.settings.debug.render-drm-device = "/dev/dri/by-path/pci-0000:c5:00.0-render";
  };
  services.upower.enable = true;

  services.asusd.enable = true;
  powerManagement.enable = true;
  services.power-profiles-daemon.enable = true;
  services.auto-cpufreq.enable = false;
  services.tlp.enable = false;
  services.logind = {
    settings.Login = {
      HandleLidSwitch = "suspend-then-hibernate";
      HandleLidSwitchExternalPower = "suspend-then-hibernate";
      HandleLidSwitchDocked = "suspend-then-hibernate";
      HibernateDelaySec = "20min";
      IdleAction = "suspend-then-hibernate";
      IdleActionSec = "30min";
    };
  };

  nixpkgs.config.allowUnfree = true;

  custom.generate-cert.enable = true;
  custom.greeter = {
    enable = true;
    renderDrmDevice = "/dev/dri/by-path/pci-0000:c5:00.0-render";
    outputs = {
      "DP-3" = {
        mode = "1920x1080@60.000";
        scale = 1.0;
        position = { x = 0; y = 0; };
      };
      "DP-2" = {
        mode = "3840x2160@144.000";
        scale = 1.5;
        position = { x = 1920; y = 0; };
        focusAtStartup = true;
      };
      "eDP-1" = {
        mode = "2880x1800@60.000";
        scale = 1.75;
        position = { x = 140; y = 1080; };
      };
    };
  };
  custom.nvidia-prime.enable = true;
  custom.pipewire.enable = true;
  custom.steam.enable = true;

  imports = [];
}
