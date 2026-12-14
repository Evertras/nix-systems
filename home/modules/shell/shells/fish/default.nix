{ config, lib, ... }:
with lib;
let
  cfg = config.evertras.home.shell.shells.fish;
  theme = config.evertras.themes.selected;

  # Pick an AWS profile with fzf, leaving the current one alone if cancelled.
  # `set` returns fzf's status here, and begin/end keeps p from leaking.
  awsProfileSelect = "begin; set -l p (aws-profile-list | fzf --height 20%); and set -x AWS_PROFILE $p; end";
in
{
  options.evertras.home.shell.shells.fish = {
    enable = mkEnableOption "Fish shell";
  };

  config = mkIf cfg.enable {
    home.file = {
      ".config/fish/completions/aws.fish" = {
        text = ''
          function __fish_complete_aws
            env COMP_LINE=(commandline -pc) aws_completer | tr -d ' '
          end

          complete -c aws -f -a "(__fish_complete_aws)"
        '';
      };
    };

    programs.fish = {
      enable = true;

      functions = {
        # Add !! and !$ to fish using the snippet below
        # https://github.com/fish-shell/fish-shell/wiki/Bash-Style-Command-Substitution-and-Chaining-(!!-!$)
        bind_bang = ''
          switch (commandline -t)
          case "!"
            commandline -t -- $history[1]
            commandline -f repaint
          case "*"
            commandline -i !
          end
        '';

        bind_dollar = ''
          switch (commandline -t)
          case "*!"
            commandline -f backward-delete-char history-token-search-backward
          case "*"
            commandline -i '$'
          end
        '';

        fish_user_key_bindings = ''
          bind ! bind_bang
          bind '$' bind_dollar

          # Ctrl+G as an easier-to-reach alias for fzf's Alt+C "cd into
          # subdirectory" widget (Alt+C still works too).
          bind \cg fzf-cd-widget
        '';

        coln = ''
          awk '{print $'$argv[1]'}'
        '';

        skip = ''
          tail -n +(math 1 + $argv[1])
        '';

        take = ''
          head -n $argv[1]
        '';
      };

      shellAbbrs = {
        aps = awsProfileSelect;
        aws-profile-select = awsProfileSelect;
        cat = "bat -p";
        cs = "claude-sandbox";
        g = "git";
        gb = "git branch";
        gc = "git commit -m";
        gd = "git diff";
        gds = "git diff --staged";
        gpf = "git push --force-with-lease origin";
        gp = "git push";
        gpu = "git push -u origin (git branch --show-current)";
        grpo = "git remote prune origin";
        gs = "git status";
        jctlu = "journalctl --user";
        k = "kubectl";
        kctx = "kubectl config use-context";
        kns = "kubectl config set-context --current --namespace";
        kssh = "kitty +kitten ssh";
        ls = "eza";
        ndf = "nix develop --command fish";
        # https://github.com/nix-community/nix-index
        nix-index = "nix run github:nix-community/nix-index#nix-index";
        nix-locate = "nix run github:nix-community/nix-index#nix-locate -- ";
        nr = "npm run";
        private = "fish --private";
        sctlu = "systemctl --user";
        # Even if we don't have it installed generally, it's annoying to type out all the time...
        t = "terraform";
        tree = "eza -T";
        unset = "set -e";
      };

      shellAliases = {
        grep = "grep --color=auto";
        mux = "tmuxinator";
        vi = "nvim";
        vim = "nvim";
        wget = "wget --hsts-file=$XDG_DATA_HOME/wget-hsts";
      };

      shellInit =
        let
          rmp = strings.removePrefix "#";
          #colorPrimary = rmp theme.colors.primary;
          #colorText = rmp theme.colors.text;
          colorUrgent = rmp theme.colors.urgent;

          mkEnvVar = name: value: "set -x ${name} ${value}";
          envVars = attrsets.mapAttrsToList mkEnvVar config.evertras.home.shell.env.vars;
        in
        ''
          set fish_greeting

          # Stop underlining
          set fish_color_valid_path

          fish_add_path -g ~/.evertras/bin

          set -gx GPG_TTY (tty)

          # Env vars from config.evertras.home.shell.env.vars
          ${concatStringsSep "\n" envVars}

          # Theme
          # TODO: Move this into theme file
          set fish_color_normal c6d0f5
          set fish_color_command 8caaee
          set fish_color_param eebebe
          set fish_color_keyword e78284
          set fish_color_quote a6d189
          set fish_color_redirection f4b8e4
          set fish_color_end ef9f76
          set fish_color_comment 838ba7
          set fish_color_error ${colorUrgent}
          set fish_color_gray 737994
          set fish_color_selection --background=414559
          set fish_color_search_match --background=414559
          set fish_color_option a6d189
          set fish_color_operator f4b8e4
          set fish_color_escape ea999c
          set fish_color_autosuggestion 737994
          set fish_color_cancel e78284
          set fish_color_cwd e5c890
          set fish_color_user 81c8be
          set fish_color_host 8caaee
          set fish_color_host_remote a6d189
          set fish_color_status e78284
          set fish_pager_color_progress 737994
          set fish_pager_color_prefix f4b8e4
          set fish_pager_color_completion c6d0f5
          set fish_pager_color_description 737994
        '';
    };
  };
}
