{
  config,
  lib,
  ...
}:
with lib;
let
  cfg = config.evertras.home.shell.mcp.cloudflare;

  # Same naming as the other fleet servers: the nix key / claude file name /
  # `paths` entry / claude server name are `cloudflare`, the container (and so
  # its DNS name) carries the `mcp-` prefix.
  fullName = "cloudflare";
  containerName = "mcp-${fullName}";

  # Cloudflare hosts the server, like Linear, but unlike Linear it needs a
  # bearer token rather than claude's own OAuth.  Putting that token in the
  # claude config would hand it to the sandbox, so instead a fleet container
  # holds it: mcp-remote connects to Cloudflare with the Authorization header
  # and speaks stdio, and supergateway bridges that to plain streamable HTTP
  # on the MCP network, exactly like the github server.
  #
  # supergateway runs the stdio command through a shell, so the header is
  # expanded from the container env there; the double quotes keep "Bearer
  # <token>" as one argument.
  stdioCmd = ''mcp-remote ${cfg.url} --header "Authorization:Bearer ''${CLOUDFLARE_API_TOKEN}"'';
in
{
  options.evertras.home.shell.mcp.cloudflare = {
    enable = mkEnableOption ''
      a read-only Cloudflare MCP server in the fleet.  It proxies Cloudflare's
      hosted Cloudflare API MCP server (`search` / `execute` / `docs` /
      `whoami`), adding an API token that only the container sees.

      Read-only is enforced by the token alone.  The server has no read-only
      mode, and its `execute` tool runs arbitrary JavaScript against any
      Cloudflare API endpoint, so there is no tool name to deny the way the
      Linear module does - a write is just a different request inside the same
      tool.  The token must therefore carry Read permissions only (plus
      `Account Resources : Read` for an account token, so the server can find
      the account id); Cloudflare rejects anything else server-side no matter
      what code the agent writes
    '';

    url = mkOption {
      type = types.str;
      default = "https://mcp.cloudflare.com/mcp";
      description = "Cloudflare's hosted MCP endpoint that the container proxies.";
    };

    tokenCommand = mkOption {
      type = types.str;
      example = "pass dev/CLOUDFLARE_MCP_API_TOKEN_READONLY";
      description = ''
        Host command run by `mcp-up`; its stdout is the Cloudflare API token.
        It must be a read-only token (see `enable`).  Like the github token, it
        lives only inside the container, via the private env-file, and is never
        exposed to claude-sandbox, which reaches the server over plain HTTP by
        name.
      '';
    };

    port = mkOption {
      type = types.port;
      default = 8500;
      description = ''
        Port the container listens on for streamable HTTP (path `/mcp`).
        Claude reaches it at `http://${containerName}:<port>/mcp` on the MCP
        network.  Pick one not used by another fleet server.
      '';
    };

    version = mkOption {
      type = types.str;
      default = "0.17.2";
      description = "mcp-remote npm version baked into the image.";
    };
  };

  config = mkIf cfg.enable {
    evertras.home.shell.mcp = {
      servers.${fullName} = {
        inherit containerName;
        image = "evertras-cloudflare-mcp";
        build = ''
          FROM node:lts-slim
          RUN npm install -g supergateway mcp-remote@${cfg.version}
          ENTRYPOINT ["supergateway"]
        '';
        args = [
          "--stdio"
          stdioCmd
          "--outputTransport"
          "streamableHttp"
          "--streamableHttpPath"
          "/mcp"
          "--port"
          (toString cfg.port)
          "--host"
          "0.0.0.0"
        ];
        # Mint the token on the host; its stdout becomes the container's
        # CLOUDFLARE_API_TOKEN via the private env-file.
        prepare = ''
          token="$(${cfg.tokenCommand})"
          printf 'CLOUDFLARE_API_TOKEN=%s\n' "$token"
        '';
      };

      # Matching claude MCP config file, reached by container DNS name.  This
      # exposes `...mcp.claude.paths.cloudflare` for wiring into a
      # claude-sandbox profile's `mcp` list (the profile must join the fleet
      # network, so unlike Linear this is not loaded globally).
      claude = {
        enable = true;
        files.${fullName}.servers.${fullName} = {
          type = "http";
          url = "http://${containerName}:${toString cfg.port}/mcp";
        };
      };
    };

    # Tell the agent up front that Cloudflare writes are not available, so it
    # explains instead of discovering it by failing, as with Linear.
    evertras.home.shell.claude-sandbox.extraInstructions = [
      ''
        The Cloudflare MCP server (`cloudflare`) is read-only: its API token only has Read permissions, so any request through `execute` that changes Cloudflare state (DNS records, zone settings, Workers, Access policies, etc.) will be rejected. Read-only Cloudflare operations work fine. If a task appears to require a Cloudflare write, don't attempt it — stop and explain that you lack write access instead.
      ''
    ];
  };
}
