{ ... }:
{
  imports = [
    ./acme.nix
    ./ddns.nix
    ./generate-cert
    ./greeter.nix
    ./home-wifi
    ./enable-nvidia-prime.nix
    ./pipewire.nix
    ./steam.nix
    ./siyuan.nix
  ];
}
