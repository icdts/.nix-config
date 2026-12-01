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
    ./reverse-proxy.nix
    ./steam.nix
    ./siyuan.nix
  ];
}
