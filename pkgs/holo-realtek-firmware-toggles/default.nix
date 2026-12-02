{
  lib,
  stdenvNoCC,
  fetchurl,
  bash,
  coreutils,
  findutils,
  gnugrep,
  iw,
}:

let
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    findutils
    gnugrep
    iw
  ];
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "holo-realtek-firmware-toggles";
  version = "1.4-1";

  src = fetchurl {
    url = "https://steamdeck-packages.steamos.cloud/archlinux-mirror/sources/holo-main/${finalAttrs.pname}-${finalAttrs.version}.src.tar.gz";
    hash = "sha256-2Z7ZwQhBSV6grizYkZZpw1758i5j9QJZ74kUxIf0J/A=";
  };

  buildInputs = [ bash ];

  dontConfigure = true;
  dontBuild = true;

  postPatch = ''
    substituteInPlace org.valve.holo-realtek-firmware-toggles.policy \
      --replace-fail "/usr/bin/holo-polkit-helpers/holo-realtek-firmware-toggles" \
                     "$out/bin/holo-polkit-helpers/holo-realtek-firmware-toggles"

    # Inject runtime PATH directly instead of using wrapProgram (wrapProgram's
    # .*-wrapped indirection changes bash's $0, breaking pkexec policy matching)
    # and pass the canonical $out path to pkexec so symlink invocations match.
    substituteInPlace holo-realtek-firmware-toggles \
      --replace-fail 'set -eu' $'set -eu\nexport PATH="${runtimePath}''${PATH:+:$PATH}"' \
      --replace-fail 'exec pkexec --disable-internal-agent "$0" "$@"' \
                     "exec pkexec --disable-internal-agent \"$out/bin/holo-polkit-helpers/holo-realtek-firmware-toggles\" \"\$@\""
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 holo-realtek-firmware-toggles \
      "$out/bin/holo-polkit-helpers/holo-realtek-firmware-toggles"
    install -Dm644 org.valve.holo-realtek-firmware-toggles.policy \
      "$out/share/polkit-1/actions/org.valve.holo-realtek-firmware-toggles.policy"

    runHook postInstall
  '';

  meta = {
    description = "SteamOS helper to toggle Realtek rtw89 low-latency firmware settings for the Steam Frame wireless adapter";
    homepage = "https://gitlab.steamos.cloud/holo/holo";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
})
