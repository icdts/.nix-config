{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.custom.greeter;
  niriBin = lib.getExe config.programs.niri.package;

  renderOutput =
    name: out:
    let
      lines =
        lib.optional (out.mode != null) ''    mode "${out.mode}"''
        ++ lib.optional (out.scale != null) "    scale ${toString out.scale}"
        ++ lib.optional (out.position != null)
          "    position x=${toString out.position.x} y=${toString out.position.y}"
        ++ lib.optional out.focusAtStartup "    focus-at-startup";
    in
    ''
      output "${name}" {
      ${lib.concatStringsSep "\n" lines}
      }'';

  niriGreeterConfig = pkgs.writeText "niri-greeter-config.kdl" (
    lib.concatStringsSep "\n\n" (
      [
        ''
          hotkey-overlay {
              skip-at-startup
          }''
        "prefer-no-csd"
        ''
          cursor {
              xcursor-theme "catppuccin-latte-light-cursors"
              xcursor-size 24
          }''
      ]
      ++ lib.optional (cfg.renderDrmDevice != null) ''
        debug {
            render-drm-device "${cfg.renderDrmDevice}"
        }''
      ++ [
        ''
          environment {
              GTK_USE_PORTAL "0"
              GDK_DEBUG "no-portals"
          }''
      ]
      ++ lib.mapAttrsToList renderOutput cfg.outputs
      ++ lib.optional (cfg.extraNiriConfig != "") cfg.extraNiriConfig
      ++ [
        ''
          window-rule {
              open-fullscreen true
          }''
        ''spawn-sh-at-startup "${lib.getExe config.services.displayManager.regreet.package}; ${niriBin} msg action quit --skip-confirmation"''
      ]
    )
    + "\n"
  );
in
{
  options.custom.greeter = {
    enable = lib.mkEnableOption "ReGreet Wayland greeter running inside Niri";

    renderDrmDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional DRM render device path passed to Niri's debug.render-drm-device.";
    };

    outputs = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            mode = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Output mode string, e.g. 1920x1080@60.000.";
            };

            scale = lib.mkOption {
              type = lib.types.nullOr (
                lib.types.oneOf [
                  lib.types.int
                  lib.types.float
                ]
              );
              default = null;
              description = "Output scale factor.";
            };

            position = lib.mkOption {
              type = lib.types.nullOr (
                lib.types.submodule {
                  options = {
                    x = lib.mkOption {
                      type = lib.types.int;
                      description = "Horizontal output coordinate.";
                    };
                    y = lib.mkOption {
                      type = lib.types.int;
                      description = "Vertical output coordinate.";
                    };
                  };
                }
              );
              default = null;
              description = "Logical output position.";
            };

            focusAtStartup = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether this output should be focused when Niri starts.";
            };
          };
        }
      );
      default = { };
      description = "Per-output Niri configuration for the greeter session.";
    };

    extraNiriConfig = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Additional KDL configuration lines appended to the greeter Niri config.";
    };
  };

  config = lib.mkIf cfg.enable {
    boot.consoleLogLevel = lib.mkDefault 3;

    services.displayManager.regreet = {
      enable = true;
      font = {
        package = pkgs.nerd-fonts.fira-code;
        name = "FiraCode Nerd Font";
        size = 14;
      };
      cursorTheme = {
        name = "catppuccin-latte-light-cursors";
        package = pkgs.catppuccin-cursors.latteLight;
      };
      settings = {
        GTK = {
          application_prefer_dark_theme = true;
        };
        commands = {
          reboot = [
            "systemctl"
            "reboot"
          ];
          poweroff = [
            "systemctl"
            "poweroff"
          ];
        };
      };
    };

    services.greetd = {
      enable = true;
      settings = {
        default_session = {
          command = "${pkgs.dbus}/bin/dbus-run-session ${niriBin} --config ${niriGreeterConfig}";
          user = "greeter";
        };
      };
    };
  };
}
