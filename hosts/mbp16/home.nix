{
  pkgs,
  config,
  inputs,
  ...
}:

let
  meethook = inputs.meethook.packages.${pkgs.stdenv.hostPlatform.system}.meethook-app;
  evenhub-simulator = pkgs.local.evenhub-simulator;
in
{
  imports = [
    ../../modules/home/languages/elixir.nix
    ../../modules/home/languages/rust.nix
    ../../modules/home/languages/python.nix
    ../../modules/home/languages/javascript.nix
    ../../modules/home/ai
    ./filmcraft.nix
    ./baku.nix
  ];

  programs.ssh.extraOptionOverrides.identityFile = "~/.ssh/id_rsa";

  home.packages = with pkgs; [
    meethook
    evenhub-simulator
    pkgs.local.claude-duet
    tailscale
  ];

  jeff.enableClaudeVoice = true;

  jeff.enableZvecGrep = true;
}
