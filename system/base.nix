{
  config,
  pkgs,
  inputs,
  profile,
  system,
  lib,
  ...
}:
let
  syspkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
  homelabCaBase64 = lib.concatStrings (
    lib.filter (line: line != "" && !(lib.hasPrefix "-----" line)) (
      lib.splitString "\n" (builtins.readFile ../certs/ca.pem)
    )
  );
in
{
  imports = [
    ../users/rn/default.nix
  ];

  nix = {
    distributedBuilds = true;
    buildMachines = [{
      hostName = "living-room.local"; # Or use its IP address if DNS isn't set up
      sshUser = "rn";
      protocol = "ssh-ng";
      # Tell the client this builder can handle both x86 and ARM builds
      systems = [ "x86_64-linux" "aarch64-linux" ];
      maxJobs = 8; # Adjust based on how many cores you want to allocate on the AMD chip
      speedFactor = 2;
      supportedFeatures = [ "nixos-test" "benchmark" "big-parallel" "kvm" ];
    }];
    extraOptions = ''
      builders-use-substitutes = true
    '';
    settings = {
      trusted-users = [ "@wheel" ];
      auto-optimise-store = lib.mkDefault (profile.autoOptimiseStore or true);
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      warn-dirty = true;
      secret-key-files = [
        config.sops.secrets."build-key.sec".path
      ];
      trusted-public-keys = [ "rn-build-key-1:sPv68G4AoMOKjKbHbX8HL21esn+6R3Z9y1UnGNxvSyc=" ];
    };
  };

  sops = {
    defaultSopsFile = ../secrets.json;
    age.keyFile = "/var/lib/sops/key.txt";
    secrets = {
      "build-key.sec" = {
        path = "/var/lib/sops/build-key.sec";
      };
      "anilist-username" = {
        owner = config.users.users.rn.name;
      };
    };
  };

  security.pki.certificateFiles = [ ../certs/ca.pem ];

  environment.etc = {
    "ssl/certs/homelab-ca.pem".source = ../certs/ca.pem;
    "firefox/policies/policies.json".text = builtins.toJSON {
      policies.Certificates = {
        ImportEnterpriseRoots = true;
        Install = [ "/etc/ssl/certs/homelab-ca.pem" ];
      };
    };
    "opt/chrome/policies/managed/homelab-ca.json".text = builtins.toJSON {
      CACertificates = [ homelabCaBase64 ];
    };
    "chromium/policies/managed/homelab-ca.json".text = builtins.toJSON {
      CACertificates = [ homelabCaBase64 ];
    };
  };

  custom.generate-cert = {
    caCertFile = ../certs/ca.pem;
  };

  boot.loader.systemd-boot.enable = inputs.nixpkgs.lib.mkIf (system == "x86_64-linux") true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = syspkgs.linuxPackages_latest;
  boot.kernelParams = [
    # Enable US 5/6 GHz Wi-Fi channels (needed for non-self-managed adapters like the Realtek Steam Frame dongle)
    "cfg80211.ieee80211_regdom=US"
  ];

  networking = {
    search = [ "local" ];
    networkmanager = {
      enable = true;
    };
  };
  custom.home-wifi.enable = lib.mkDefault true;

  services.printing.enable = true;
  systemd.services.cups-browsed = {
    after = [ "cups.service" ];
    serviceConfig.TimeoutStopSec = "5s";
  };
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
    settings.server.use-ipv6 = false;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
      publish-aaaa-on-ipv4 = false;
      publish-workstation = true;
    };
  };

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  time.timeZone = "America/Chicago";

  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      AcceptEnv = [
        "TERM"
        "LANG"
        "LC_*"
        "LANGUAGE"
        "COLORTERM"
      ];
    };
    allowSFTP = true;
  };

  security = {
    sudo = {
      wheelNeedsPassword = false;
      enable = true;
    };
  };

  users.mutableUsers = false;

  system.stateVersion = "24.05";
  catppuccin = lib.mkIf profile.graphical {
    enable = true;
    autoEnable = true;
    flavor = "mocha";
  };

  environment.systemPackages = with syspkgs; [
    git
    gnumake
  ];
  environment.enableAllTerminfo = false;
  users.defaultUserShell = syspkgs.bash;

  fonts = lib.mkIf profile.graphical {
    enableDefaultPackages = true;
    packages = with syspkgs; [
      nerd-fonts.fira-code
      nerd-fonts.noto
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];
  };
}
