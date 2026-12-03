# NixOS Config Workspace Rules

## Module & Host Organization
- Put reusable service/feature setup ("how it is set up") in `module/nixos/<name>.nix` under `options.custom.<name>` (imported in `module/nixos/default.nix`).
- Keep `hosts/<host>/configuration.nix` limited to *what* the host enables and host-specific values (hostnames, PCI/DRM addresses, monitor layouts, IPs, routes, secret names).

## Deployment & Flakes
- Deploy `rnl` locally with: `sudo -n nixos-rebuild switch --flake /home/rn/.nix-config#rnl`.
- Deploy `living-room` remotely with: `nixos-rebuild switch --sudo --target-host rn@living-room.local --build-host rn@living-room.local --flake /home/rn/.nix-config#living-room`.
- Deploy Pi hosts (`infra`, `home-assistant`, `voron24`) remotely without rebuilding SD images using: `nixos-rebuild switch --sudo --target-host rn@<host>.local --flake /home/rn/.nix-config#<host>`.
- Stage newly created files with `git add -N <path>` before running `nix build` or `nixos-rebuild` so Nix flakes can see them.
- When referencing repo paths (e.g., `certs/ca.pem`) inside derivations or systemd scripts, use Nix string interpolation (`"${path}"`), never `toString path`, so the file is copied into the store closure for remote builds.
- `home-assistant` (Pi 3B, ~860 MiB RAM, no swap) is tight on memory; place shared network/infra services on `infra` (`192.168.1.3`, Pi 3B with zram) instead.
- On `voron24` (`192.168.1.2`), NixOS's `services.moonraker` module does not auto-restart `moonraker.service` when `/etc/moonraker.cfg` changes—restart `moonraker` manually after editing Moonraker settings (e.g. `cors_domains`).

## Homelab PKI & Certificates
- The name-constrained Homelab Root CA public cert is tracked at `certs/ca.pem` (permitted: `.local`, `rnolz.oijfa.com`, `*.rnolz.oijfa.com`, and private IPv4 ranges). Its private key lives only in `secrets.json` (`key.pem`, `0400 root:root` on hosts using `custom.generate-cert`).
- Prefer declarative `custom.generate-cert.certs.<name>` for new HTTPS services (use `keyType = "rsa"` for services like Sunshine that require RSA 2048).
- For publicly trusted LAN HTTPS without client CA imports (e.g., phones/tablets), `infra` (`192.168.1.3`) manages Let's Encrypt `*.rnolz.oijfa.com` (EC256 via Spaceship DNS-01) using `custom.acme`, pushes renewals to EdgeRouter (`192.168.1.1`) and `voron24` (`192.168.1.2`), and reverse-proxies UniFi (`unifi.rnolz.oijfa.com` → `https://192.168.1.4`) via `custom.reverse-proxy`.
- Spaceship DNS-01 overwrites concurrent TXT records on the same FQDN—do not combine apex and wildcard (`example.com` + `*.example.com`) in a single `custom.acme` cert entry.
- UniFi OS (`unifi-core`) rejects ECDSA certs in `/data/unifi-core/config/unifi-core.{crt,key}` and regenerates a self-signed cert on restart; prefer reverse-proxying via `infra`'s `custom.reverse-proxy` rather than overwriting the Cloud Key's internal cert.
- Chrome/Chromium `CACertificates` enterprise policies require **base64 DER** (PEM headers and newlines stripped), not raw PEM.

## Network Appliances & Safety
- Always show the exact commands and obtain explicit user approval before running **any** command on the EdgeRouter 4 (`ubnt@192.168.1.1`) or UniFi Cloud Key (`root@192.168.1.4`), and always verify target block devices with `lsblk` before flashing SD cards.
- Keep internal `*.rnolz.oijfa.com` services LAN-only (via EdgeRouter `static-host-mapping`); never add WAN firewall rules, port forwards, or public DNS entries without explicit user confirmation.
- On EdgeOS (`ubnt@192.168.1.1`), `set system login user ubnt authentication public-keys ...` regenerates `/home/ubnt/.ssh/authorized_keys` strictly from `config.boot` (include all required keys such as `rn` and `infra-acme`), and `set system static-host-mapping host-name <name> inet <ip>` appends rather than replaces existing IPs (`delete` the old `inet` entry when changing an IP).

## Networking & Avahi
- Keep both `services.avahi.settings.server.use-ipv6 = false` and `services.avahi.settings.publish.publish-aaaa-on-ipv4 = false` so IPv6 address transitions do not trigger `.local` hostname self-conflicts (e.g., `living-room-2.local`). Host IPv6 networking remains enabled.

## Steam, Jovian-NixOS & Packaging
- `living-room` runs `jovian.steam` (`pkgs.jovianPackages.steam`), not `programs.steam.package`.
- Steam runs inside a `bwrap` FHS sandbox with `PR_SET_NO_NEW_PRIVS`: setuid binaries (`pkexec`, `sudo`) and file capabilities (`setcap`) cannot elevate inside the sandbox. Prefer host-side hooks (e.g., `NetworkManager-dispatcher` scripts) for privileged hardware toggles.
- When packaging `pkexec`-invoked shell scripts (e.g., for Jovian-NixOS), do **not** use `wrapProgram` — its `.wrapped` indirection changes bash's `$0` and breaks `org.freedesktop.policykit.exec.path` matching. Inject `PATH` directly into the script and pass the canonical `$out/...` path to `pkexec`.
