{
  config,
  everlib,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.evertras.home.shell.core;
  theme = config.evertras.themes.selected;
in
{
  imports = everlib.allSubdirs ./.;

  options.evertras.home.shell.core = {
    prompt = mkOption {
      type = types.str;
      default = "starship";
    };

    # Note: need to bootstrap a GPG key before setting this,
    # maybe a better way in the future for fresh installs
    gpgKey = mkOption {
      type = with types; nullOr str;
      default = null;
    };

    shellBin = mkOption {
      type = types.str;
      default = "${pkgs.fish}/bin/fish";
    };
  };

  config = {
    home = {
      packages = with pkgs; [
        # General terminal tools
        unstable.awscli2 # Explicitly want v2, not the programs.awscli setting
        azure-cli # Azure CLI
        claude-code # Claude AI
        cloc # Count lines of code
        dig # DNS lookup
        entr # run commands on file changes
        gcc # for compiling things
        git # for git
        gnumake # for everything
        gum # for terminal scripts https://github.com/charmbracelet/gum
        ncdu # disk space usage
        nethogs # network usage monitoring
        openssl # for certs, hashing, etc
        pinentry-curses # for gpg
        ranger # file explorer
        rclone # sync files to/from cloud storage
        scc # code stats
        sipcalc # for IP calculations
        unzip # for unzipping things
        wget # for downloading things quickly
        whois # DNS info
        zip # for zipping things

        # Base tool upgrades
        bat # cat with syntax highlighting / paging
        btop # fancy top
        eza # nicer ls
        ripgrep # for nvim plugin searching in particular
        silver-searcher-ng # for searching, does some things that rg doesn't (like -F for fixed strings)
        xh # Friendlier curl

        # Extras
        ssm-session-manager-plugin
        crane
        glow
        google-cloud-sdk
        kubectl
        kubelogin
        terraform

        # AI / ML
        # Run LLMs locally. Only expose the ollama binary itself; the package
        # also ships helper binaries (e.g. bin/generator) that collide with
        # other packages like kubepug.
        (runCommand "ollama-bin" { } ''
          mkdir -p $out/bin
          ln -s ${ollama}/bin/ollama $out/bin/ollama
        '')
        python3Packages.huggingface-hub # Hugging Face CLI (hf)

        # Data processing
        asciigraph
        fx
        jless
        jq
        pandoc
        yq

        # Format nix things
        nixfmt

        # Funsies
        cynomys
        dockerhub-tui
        fastfetch
        presenterm
        quickview
        toipe
      ];

      # This is janky because docker CLI wants to overwrite config.json for credentials...
      file.".docker/config-base.json" = {
        text = ''
          { "credsStore": "pass" }
        '';
        onChange = ''
          # Don't overwrite if it's already there, this is just a sneaky bootstrap...
          if [ ! -f ~/.docker/config.json ]; then
            cat ~/.docker/config-base.json > ~/.docker/config.json
          fi
        '';
      };

      # Nix's gpg-agent defaults to a pinentry path inside its own store path that doesn't exist
      file.".gnupg/gpg-agent.conf".text = ''
        pinentry-program ${pkgs.pinentry-curses}/bin/pinentry-curses
      '';

      sessionVariables = {
        EDITOR = "nvim";
        SHELL = cfg.shellBin;
      };
    };

    programs = {
      direnv = {
        enable = true;
        nix-direnv.enable = true;
      };

      fzf = {
        enable = true;

        # https://minsw.github.io/fzf-color-picker/
        colors = {
          # Where typing
          prompt = theme.colors.primary;

          # The ">" pointer at the current line
          pointer = theme.colors.primary;

          # Selected line: a dark background with light text, so the
          # highlight bar reads as a subtle dark tint rather than a
          # bright block. (theme.colors.highlight is a light pastel and
          # made this far too bright.)
          "bg+" = theme.colors.darker;
          "fg+" = theme.colors.text;

          # Matched characters
          "hl" = theme.colors.primary;
          "hl+" = theme.colors.highlight;
        };
      };

      gpg = {
        enable = true;
        settings = { };
      };

      tealdeer = {
        enable = true;

        settings = {
          updates.auto_update = true;
        };
      };

      # Nicer cd
      # https://github.com/ajeetdsouza/zoxide
      zoxide.enable = true;
    };

    evertras.home.shell = {
      shells = {
        bash.enable = mkDefault true;
        fish.enable = mkDefault true;
      };

      editorconfig.enable = mkDefault true;
      starship.enable = cfg.prompt == "starship";
      tmux.enable = mkDefault true;

      dashlane.enable = mkDefault true;

      git = {
        enable = mkDefault true;
        gpgKey = cfg.gpgKey;
      };

      pass = mkIf (cfg.gpgKey != null) {
        enable = true;
        gpgKey = cfg.gpgKey;
      };

      # Backed by pass, so only possible with a GPG key
      aws-vault.enable = mkDefault (cfg.gpgKey != null);
    };
  };
}
