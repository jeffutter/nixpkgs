# Baku: headless Blender that agents drive through `ba`, as a CLI with its skill or over MCP.
{ pkgs, lib, ... }:

let
  # No --session: a fixed name would make concurrent agents share one live scene.
  server = {
    command = lib.getExe pkgs.local.baku;
    args = [ "mcp" ];
  };
in
{
  home.packages = [ pkgs.local.baku ];

  programs.claude-code.skills.baku = "${pkgs.local.baku}/share/skills/baku";

  programs.claude-code.mcpServers.baku = server;
  # The shared list, which pi reads.
  programs.mcp.servers.baku = server;
}
