{ config, lib, ... }:
with lib;
let
  cfg = config.evertras.home.desktop.bars.waybar;
  theme = config.evertras.themes.selected;
  palette = (import ../../../../../shared/themes/palette-catppuccin.nix).Frappe;
in
{
  options.evertras.home.desktop.bars.waybar = {
    enable = mkEnableOption "Enable Waybar";

    outputs = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "eDP-1" ];
      description = ''
        Outputs to show the bar on, matched by connector name or monitor
        description. An empty list shows the bar on every output.
      '';
    };

    # Only which modules appear, and in what order.  Each module's own
    # settings stay in this file; other modules can add their own definitions
    # by merging into programs.waybar.settings.mainBar, so any string is
    # allowed here rather than a fixed enum.
    modules =
      let
        mkModulesOption =
          position: default:
          mkOption {
            type = types.listOf types.str;
            inherit default;
            description = ''
              Modules to show on the ${position} of the bar, in order. A module
              listed here must have a definition, either in the waybar module
              itself or merged in via programs.waybar.settings.mainBar.
            '';
          };
      in
      {
        left = mkModulesOption "left" [
          "battery"
          "keyboard-state"
          "niri/language"
          "network"
          "custom/vpn"
          "niri/workspaces"
        ];

        center = mkModulesOption "center" [ ];

        right = mkModulesOption "right" [
          "pulseaudio"
          "bluetooth"
          "backlight"
          "clock"
        ];
      };

    expandCenter = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Stretch the center modules across all the space left between the left
        and right modules, so the center block reaches their edges.  This
        centers the center block in that gap rather than on the screen.
      '';
    };

    monitorNetworkInterface = mkOption {
      type = types.str;
      default = "wlo1";
      description = "The network interface to monitor for network status";
    };

    style = mkOption {
      type = types.str;
      default = "bubbles";
      description = "The style to use in the styles subdir";
    };

    battery = {
      name = mkOption {
        type = types.str;
        default = "BAT1";
        description = "Name of the battery, found in /sys/class/power_supply";
      };

      hideWhenPlugged = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Only show the battery module while actually running on battery, so
          the bar stays quiet whenever the machine is on wall power.
        '';
      };
    };
  };

  config = mkIf cfg.enable {
    programs.waybar = {
      enable = true;

      settings = {
        # Omitting `output` entirely is what tells waybar to draw the bar on
        # every monitor, so only set it when outputs are actually pinned
        mainBar = mkMerge [
          (
            optionalAttrs (cfg.outputs != [ ]) { output = cfg.outputs; }
            // {
              modules-left = cfg.modules.left;
              modules-center = cfg.modules.center;
              modules-right = cfg.modules.right;

              "niri/workspaces" = {
                format = "{value}";
              };

              "niri/language" = {
                format-ja = "JP";
                format-en = "EN";
              };

              "battery" = {
                bat = cfg.battery.name;
                interval = 60;
                states = {
                  "low" = 30;
                };
                format = "{icon} {capacity}%";
                format-icons = [
                  ""
                  ""
                  ""
                  ""
                  ""
                ];
                max-length = 25;
              }
              # An empty format makes waybar drop the module's label entirely, so
              # spelling out an empty format for every status that isn't
              # "discharging" is what hides the indicator while on wall power.  A
              # status is the contents of /sys/class/power_supply/<bat>/status,
              # lowercased with spaces turned into dashes, plus waybar's own
              # synthesized "plugged" for a charged battery on a live adapter.
              // optionalAttrs cfg.battery.hideWhenPlugged {
                format-charging = "";
                format-full = "";
                format-not-charging = "";
                format-plugged = "";
              };

              "backlight" = {
                format = "{percent} {icon}";
                format-icons = [
                  "󱩎"
                  "󱩏"
                  "󱩐"
                  "󱩑"
                  "󱩒"
                  "󱩓"
                  "󱩔"
                  "󱩕"
                  "󱩖"
                  "󰛨"
                ];
              };

              # Show date and time
              "clock" = {
                format = "{:%a %b %d %H:%M %Y}";
                interval = 60;
                max-length = 50;
              };

              "keyboard-state" = {
                numlock = true;

                format.numlock = "{icon}";

                format-icons = {
                  locked = "";
                  unlocked = "";
                };
              };

              "network" = {
                interface = cfg.monitorNetworkInterface;
                format = "{ifname}";
                format-wifi = "  {essid} ({signalStrength}%)";
                format-ethernet = "󰊗 {ipaddr}/{cidr}";
                format-disconnected = "  None";
                tooltip-format = "󰊗 {ifname} via {gwaddr}";
                tooltip-format-wifi = "  {essid} ({signalStrength}%)";
                tooltip-format-ethernet = " {ifname}";
                tooltip-format-disconnected = "Disconnected";
                max-length = 50;
              };

              "bluetooth" = {
                on-click = "headphones-toggle";
              };

              "pulseaudio" = {
                format = "{volume} 󰓃 ";
                format-bluetooth = "{volume} 󰋋 ";
                format-muted = "{volume}  ";
                max-volume = 40;
                on-click = "volume-mute-toggle";
              };

              /*
                For some fun later
                "custom/hello-from-waybar" = {
                  format = "hello {}";
                  max-length = 40;
                  interval = "once";
                  exec = pkgs.writeShellScript "hello-from-waybar" ''
                    echo "from within waybar"
                  '';
                };
              */
            }
          )

          # A fixed center is always given only its natural width, so it has
          # to give up its fixed position to grow into the gap.  The modules
          # themselves must expand as well or the box grows around them while
          # they keep their natural width.
          (mkIf cfg.expandCenter (
            {
              fixed-center = false;
              expand-center = true;
            }
            // genAttrs cfg.modules.center (_: {
              expand = true;
            })
          ))
        ];
      };

      style =
        import ./styles/${cfg.style}.nix { inherit theme palette; }
        # Appended last so it wins over the style's own #battery rules: the
        # label is empty in these statuses, so drop the padding and border
        # too and leave no stray bubble sitting in the bar
        + optionalString cfg.battery.hideWhenPlugged ''

          #battery.charging,
          #battery.full,
          #battery.not-charging,
          #battery.plugged {
            padding: 0;
            margin: 0;
            border: none;
            background-color: transparent;
          }
        '';

      systemd.enable = true;
    };
  };
}
