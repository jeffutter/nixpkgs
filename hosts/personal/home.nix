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
    ../../modules/home/languages/ai.nix
  ];

  programs.ssh.extraOptionOverrides.identityFile = "~/.ssh/id_rsa";

  home.packages = [ evenhub-simulator ];

  jeff.enableClaudeVoice = true;
}
