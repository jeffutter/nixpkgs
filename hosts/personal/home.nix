{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

let
  evenhub-simulator = pkgs.local.evenhub-simulator;
in
{
  imports = [
    ../../modules/home/languages/elixir.nix
    ../../modules/home/languages/rust.nix
    ../../modules/home/languages/python.nix
    ../../modules/home/languages/javascript.nix
    ../../modules/home/ai
  ];

  programs.ssh.extraOptionOverrides.identityFile = "~/.ssh/id_rsa";

  home.packages = [
    evenhub-simulator
    pkgs.local.claude-duet
  ];

  jeff.enableClaudeVoice = true;
}
