{
  config,
  lib,
  nerdfonts,
  pkgs,
  ...
}:
let
  themes = import ../../../shared/themes/themes.nix { inherit pkgs lib; };
  theme = themes.mkCatppuccin { color = "Green"; };

  fontOverrides = {
    main = nerdfonts.make "CaskaydiaCove";
    terminal = nerdfonts.make "Hasklug";
  };

  gpgKey = "57F346A9FC11B688";
  wirelessInterface = "wlp0s20f3";
in
{
  imports = [
    ../../modules
    ../../../shared/themes/select.nix
  ];

  evertras.themes.selected = (theme // { fonts = (theme.fonts // fontOverrides); });

  evertras.home = {
    core.username = "evertras";

    tiledb.enable = true;

    audio = {
      enable = true;
      enableDesktop = true;
      headphonesMacAddress = "EC:66:D1:B8:95:88";
      volumeLimit = 60;
    };

    laptop = {
      enable = true;

      # Half an hour of nobody touching it on battery is a real "goodnight".
      # Plugged in it stays up forever, lid open or shut.
      suspendOnBatteryIdleMinutes = 30;
    };

    shell = {
      core = { inherit gpgKey; };

      coding = {
        go.enable = true;
        nodejs.enable = true;
        rust.enable = true;
      };

      # Read-only GitHub MCP server, run as part of the dockerized MCP fleet
      # (bring it up with `mcp-up`).  Its definition lives in the main repo.
      #
      # `--toolsets` replaces the server's default selection rather than
      # appending, so the list re-states the defaults
      # (context/repos/issues/pull_requests/users/orgs) plus `actions` for
      # read-only access to GHA workflows, runs, and job logs.
      mcp.github = {
        enable = true;
        toolsets = [
          "context"
          "repos"
          "issues"
          "pull_requests"
          "users"
          "orgs"
          "actions"
        ];
      };

      # sem semantic-diff MCP server: a local, offline binary baked into the
      # sandbox image and loaded in every sandbox (no fleet container, no
      # network).  Rebuild the image with `claude-sandbox --rebuild` to pick
      # it up.
      mcp.sem.enable = true;

      # Linear, read-only: claude talks straight to Linear's hosted read-only
      # endpoint (no fleet container, no credential here), with the mutating
      # tool names denied locally as a backstop.  The claude.ai Linear
      # connector is disconnected at claude.ai - its own per-tool blocking did
      # not actually stop writes - and denied here so it can't come back.
      # Run `/mcp` in a sandbox once to do Linear's OAuth flow.
      mcp.linear.enable = true;

      # Codex mirror of claude-sandbox: same profiles, MCP servers, and
      # mounted dirs, with ChatGPT/Codex as the agent.
      codex-sandbox.enable = true;

      claude-sandbox.profiles.nix = {
        dirs = [
          "$HOME/dev/github/evertras/nix"
          "$HOME/dev/github/evertras/nix-tdb"
        ];

        # Join the fleet network so claude can reach the GitHub MCP server by
        # DNS over HTTP, while staying isolated from the host.
        network = config.evertras.home.shell.mcp.network;
        mcp = [ config.evertras.home.shell.mcp.claude.paths.github ];

        instructions = ''
          # Related Repositories

          Two sibling repositories are mounted here:

          - **`nix`** (`/sandbox/home/evertras/dev/github/evertras/nix/`) — this repo: the base personal Nix / home-manager configuration and reusable modules (the MCP-server fleet module, the claude-sandbox module, shell/desktop/system modules).
          - **`nix-tdb`** (`/sandbox/home/evertras/dev/github/evertras/nix-tdb/`) — a TileDB-specific overlay that consumes this repo's modules and supplies the concrete config: the actual MCP servers (k8s clusters, Grafana), AWS profiles/roles, TileDB devshells, and the `tile-ai` claude-sandbox profile.

          The two are tightly coupled: generic options and their `example` docs live in `nix`, while the values that fill them in live in `nix-tdb`. When a request touches MCP servers, claude-sandbox profiles, AWS/k8s setup, or any TileDB-specific configuration, check `nix-tdb` as well — the answer or change often spans both repos (e.g. a module option in `nix`, its usage in `nix-tdb`).
        '';
      };

      funcs = {
        copy.body = ''
          if [ -n "''${1:-}" ]; then
            src="$1"
          else
            src=$(mktemp)
            trap 'rm -f "$src"' EXIT
            cat > "$src"
          fi
          wl-copy < "$src"
          echo -n "Char count: "
          wc --chars "$src" | awk '{print $1}'
          cat "$src"
        '';
      };
    };

    desktop = {
      enable = true;

      bars.waybar = {
        battery = {
          name = "BAT0";

          # Docked most of the time, so the battery is only worth a spot in
          # the bar when it's actually being drained
          hideWhenPlugged = true;
        };

        monitorNetworkInterface = wirelessInterface;

        # Let the clock's top border run all the way to the side modules
        expandCenter = true;

        # Same as the module defaults, spelled out here so this machine's bar
        # can be rearranged without touching the shared module
        modules = {
          left = [
            "network"
            "custom/vpn"
            "battery"
          ];

          center = [ "clock" ];

          right = [
            "niri/workspaces"
          ];
        };
      };

      display.sleep.standbyMinutes = 20;

      discord.enable = true;

      notifications = {
        origin = "top-left";
        timeoutSeconds.kitty = 1;
      };

      terminals.kitty = {
        fontName = fontOverrides.terminal.name;
        fontSize = 12;
        opacity = 1;
      };

      wallpaper = {
        randomWallpapersDir = "~/dev/github/evertras/wallpapers/external-rotation";
      };

      windowmanager = {
        niri = {
          enable = true;
          borderWidthPixels = 2;
          scaleMain = 1;
        };
      };
    };
  };

  home = {
    packages = with pkgs; [
      packer
      slack
    ];

    sessionVariables = {
      # Decrypt rclone's encrypted config via pass instead of prompting
      RCLONE_PASSWORD_COMMAND = "pass show rclone/config";
    };

    # Don't change this, this is the initial install version
    stateVersion = "23.05"; # Please read the comment before changing.
  };
}
