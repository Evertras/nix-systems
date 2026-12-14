{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.evertras.home.shell.aws-vault;

  regionOf = p: if p.region != null then p.region else cfg.defaultRegion;

  mkSection =
    header: attrs:
    let
      lines = mapAttrsToList (k: v: "${k}=${toString v}") (filterAttrs (_: v: v != null) attrs);
    in
    concatStringsSep "\n" ([ "[${header}]" ] ++ lines) + "\n";

  credentialProcessFor =
    cp:
    concatStringsSep " " (
      [
        "${pkgs.aws-vault}/bin/aws-vault"
        "export"
        "--format=json"
      ]
      ++ optional cp.noSession "--no-session"
      ++ [ cp.profile ]
    );

  awsConfig = concatStringsSep "\n" (
    [ "# READONLY FROM NIX: edit evertras.home.shell.aws-vault.profiles instead" ]
    ++ optional (cfg.defaultRegion != null) (mkSection "default" { region = cfg.defaultRegion; })
    ++ mapAttrsToList (
      name: p:
      mkSection "profile ${name}" (
        {
          region = regionOf p;
        }
        // optionalAttrs (p.credentialProcess.profile != null) {
          credential_process = credentialProcessFor p.credentialProcess;
        }
        // p.settings
      )
    ) cfg.profiles
  );
in
{
  options.evertras.home.shell.aws-vault = {
    # Uses pass as the backend, so this needs a GPG key for pass
    enable = mkEnableOption "aws-vault";

    passPrefix = mkOption {
      type = types.str;
      default = "aws-vault";
      description = "Directory in the password store to keep aws-vault entries under";
    };

    sessionTTL = mkOption {
      type = types.str;
      default = "12h";
    };

    defaultRegion = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        Region for the [default] section, and for any profile that doesn't
        set its own.
      '';
    };

    profiles = mkOption {
      default = { };
      description = ''
        Profiles to write to ~/.aws/config.  When any are set, the file
        becomes read-only and managed by Nix.

        A profile is either one that aws-vault reads (role_arn,
        source_profile, mfa_serial, ...: put them in `settings`), or one
        whose credentials come from `aws-vault export` of such a profile via
        credential_process (set `credentialProcess.profile`).  Keep the two
        apart: the AWS SDKs prefer role_arn/source_profile over
        credential_process, so a profile with both would bypass aws-vault.
        Select a credential_process profile with AWS_PROFILE or --profile;
        no `aws-vault exec` shell is needed.
      '';
      example = literalExpression ''
        {
          # Holds the long-lived keys (aws-vault add vault-base)
          vault-base.settings = {
            mfa_serial = "arn:aws:iam::111111111111:mfa/me";
            mfa_process = "my-otp-command";
          };
          vault-dev.settings = {
            source_profile = "vault-base";
            include_profile = "vault-base";
            role_arn = "arn:aws:iam::222222222222:role/dev-admin";
            duration_seconds = 43200;
          };
          dev.credentialProcess.profile = "vault-dev";
        }
      '';
      type = types.attrsOf (
        types.submodule {
          options = {
            settings = mkOption {
              type = with types; attrsOf (nullOr (either str int));
              default = { };
              description = "Raw keys for the profile's section.";
            };

            region = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Region for this profile; falls back to defaultRegion.";
            };

            credentialProcess = {
              profile = mkOption {
                type = types.nullOr types.str;
                default = null;
                description = "aws-vault profile to export credentials from.";
              };

              noSession = mkOption {
                type = types.bool;
                default = true;
                description = ''
                  Pass --no-session to aws-vault export.  For a role profile
                  this assumes the role (with MFA) straight from the stored
                  keys, skipping GetSessionToken.  For a profile without a
                  role it hands out the long-lived keys themselves, with no
                  MFA, so turn this off for those.
                '';
              };
            };
          };
        }
      );
    };
  };

  config = mkIf cfg.enable {
    home = {
      packages = [ pkgs.aws-vault ];

      # https://github.com/99designs/aws-vault/blob/master/USAGE.md#environment-variables
      sessionVariables = {
        AWS_VAULT_BACKEND = "pass";
        AWS_VAULT_PASS_PREFIX = cfg.passPrefix;
        AWS_SESSION_TOKEN_TTL = cfg.sessionTTL;
      };

      file.".aws/config" = mkIf (cfg.profiles != { }) { text = awsConfig; };
    };

    # aws-<profile> expands to selecting that profile, for each one you can
    # actually select (the credential_process ones, not aws-vault's own)
    programs.fish.shellAbbrs = mapAttrs' (
      name: _: nameValuePair "aws-${name}" "set -x AWS_PROFILE ${name}"
    ) (filterAttrs (_: p: p.credentialProcess.profile != null) cfg.profiles);

    evertras.home.shell.pass.enable = true;
  };
}
