# FilmCraft video editor, with an MCP server that edits the open window.
#
# The app only accepts agents when started with --control and a shared token, so
# start it with `filmcraft-agent` for Claude to drive it. A launch from
# Spotlight or the Dock is a normal editor that agents cannot reach.
{ pkgs, lib, ... }:

let
  port = "9886";

  # Sets FILMCRAFT_CONTROL_TOKEN from a private file, creating it on first use.
  # A persistent token lets the app and the MCP server start in either order.
  loadToken = ''
    tokenFile="''${XDG_STATE_HOME:-$HOME/.local/state}/filmcraft/control-token"
    if [[ ! -s $tokenFile ]]; then
      mkdir -p "''${tokenFile%/*}"
      (umask 077 && openssl rand -hex 32 >"$tokenFile")
    fi
    FILMCRAFT_CONTROL_TOKEN=$(<"$tokenFile")
    export FILMCRAFT_CONTROL_TOKEN
  '';

  wrapper =
    name: command:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        pkgs.coreutils
        pkgs.openssl
      ];
      text = loadToken + command;
    };

  filmcraft-agent = wrapper "filmcraft-agent" ''
    exec ${lib.getExe pkgs.filmcraft} --control ${port} "$@"
  '';
  filmcraft-mcp = wrapper "filmcraft-mcp" ''
    exec ${pkgs.filmcraft}/bin/filmcraft-cli mcp --bridge 127.0.0.1:${port}
  '';

  server.command = lib.getExe filmcraft-mcp;
in
{
  home.packages = [
    pkgs.filmcraft
    filmcraft-agent
    # On PATH so that Claude Desktop's config has a path that survives rebuilds.
    filmcraft-mcp
  ];

  programs.claude-code.mcpServers.filmcraft = server;
  # The shared list, which pi reads.
  programs.mcp.servers.filmcraft = server;
}
