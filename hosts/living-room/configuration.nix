{ config, pkgs, lib, inputs, ... }:
{
  networking.hostName = "living-room";

  hardware.graphics = {
    enable = true;
  };

  boot = {
    kernelModules = [
      "amdgpu"
    ];
    kernelParams = [
      "amdgpu.sg_display=0"
    ];
    binfmt.emulatedSystems = [ "aarch64-linux" ];
  };
  swapDevices = [ { device = "/dev/disk/by-uuid/2cd5f388-92f9-47c2-812c-53016357de2c"; } ];

  environment.systemPackages = with pkgs; [
    networkmanagerapplet
    orca-slicer
    android-tools
    inputs.ecs.packages.${pkgs.stdenv.hostPlatform.system}.ecs-tv
  ];

  services.fstrim.enable = true; # ssd health

  hardware.bluetooth.enable = true; # enables support for Bluetooth

  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };
  services.blueman.enable = true;

  powerManagement.enable = true;
  # powerManagement.cpuFreqGovernor = lib.mkDefault "performance";
  services.auto-cpufreq.enable = false;
  services.tlp.enable = false;

  nixpkgs.config.allowUnfree = true;

  custom.generate-cert.enable = true;
  custom.pipewire.enable = true;
  custom.steam.enable = true;



  jovian = {
    steam = {
      enable = true;
      autoStart = true;
      user = "rn";
      desktopSession = "plasma"; # This is where you pick your "Desktop Mode"
    };
    devices.steamdeck.enable = false; # Set to false since this is a desktop
  };

  fileSystems."/mnt/sharedrive" = {
    device = "/dev/disk/by-label/sharedrive";
    fsType = "ext4";
    options = [
      "noauto"
      "x-systemd.automount"
      "x-systemd.idle-timeout=60"
    ];
  };

  services.samba = {
    enable = true;
    openFirewall = true; # Automatically opens ports 137, 138, 139, 445
    settings = {
      global = {
        "workgroup" = "WORKGROUP";
        "server string" = "living-room Samba Server";
        "netbios name" = "living-room";
        "security" = "user";
      };
      # The name of the share as it will appear in Windows
      "living-room Drive" = {
        path = "/mnt/sharedrive";
        browseable = "yes";
        "read only" = "no";
        "guest ok" = "no";
        "create mask" = "0644";
        "directory mask" = "0755";
        "force user" = "rn";
        "force group" = "users";
      };
    };
  };

  services.samba-wsdd = {
    enable = true;
    openFirewall = true;
  };

  # Avoid dual-interface (enp119s0 + wlp116s0) mDNS hostname conflicts
  services.avahi.settings.server.allow-interfaces = [ "enp119s0" ];

  custom.generate-cert.certs.sunshine = {
    commonName = "living-room.local";
    san = [
      "living-room.local"
      "living-room.rnolz.oijfa.com"
      "192.168.1.232"
    ];
    keyType = "rsa";
    owner = "rn";
    group = "users";
  };

  # Remote viewing/control of Gamescope Gaming Mode via Moonlight
  services.sunshine = {
    enable = true;
    autoStart = true;
    capSysAdmin = true; # Required for KMS capture under Gamescope
    openFirewall = true;
    settings = {
      cert = "/var/lib/local-certs/sunshine/cert.pem";
      pkey = "/var/lib/local-certs/sunshine/key.pem";
      csrf_allowed_origins = "https://living-room.local:47990,https://living-room.rnolz.oijfa.com:47990,https://192.168.1.232:47990";
    };
  };

  # Enable Plasma for when you "Switch to Desktop"
  services.desktopManager.plasma6.enable = true;
  # services.displayManager.sddm.enable = false;

  systemd.targets.sleep.enable = false;
  systemd.targets.suspend.enable = false;
  systemd.targets.hibernate.enable = false;
  systemd.targets.hybrid-sleep.enable = false;

  # Keep Steam from calling the masked suspend.target and getting stuck on the suspend animation
  systemd.user.services.steam-disable-idle-suspend = {
    description = "Disable Steam idle auto-suspend in config.vdf";
    before = [ "steam-launcher.service" ];
    requiredBy = [ "steam-launcher.service" ];
    serviceConfig.Type = "oneshot";
    script = ''
      config="$HOME/.local/share/Steam/config/config.vdf"
      [ -f "$config" ] || exit 0
      ${pkgs.python3}/bin/python3 - "$config" <<'EOF'
      import os, re, sys, tempfile

      path = sys.argv[1]
      with open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
          text = f.read()

      pattern = re.compile(r'("System"\s*\{\s*\n)([ \t]*"HostID"[^\n]*\n)([^}]*\})', re.DOTALL)
      m = pattern.search(text)
      if not m:
          sys.exit(0)

      header, hostid_line, body = m.group(1), m.group(2), m.group(3)
      indent = re.match(r'^([ \t]*)', hostid_line).group(1)

      for key in ("IdleSuspendBatterySeconds", "IdleSuspendACSeconds"):
          key_re = re.compile(rf'^([ \t]*"{key}"[ \t]+)"[^"]*"', re.MULTILINE)
          if key_re.search(body):
              body = key_re.sub(r'\g<1>"0"', body, count=1)
          else:
              body = f'{indent}"{key}"\t\t"0"\n' + body

      new_text = text[:m.start()] + header + hostid_line + body + text[m.end():]
      if new_text != text:
          fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".config.vdf.")
          with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape") as f:
              f.write(new_text)
          os.chmod(tmp, os.stat(path).st_mode & 0o777)
          os.replace(tmp, path)
      EOF
    '';
  };

  imports = [];
}
