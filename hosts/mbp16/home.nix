{
  pkgs,
  config,
  inputs,
  ...
}:

let
  meethook = inputs.meethook.packages.${pkgs.stdenv.hostPlatform.system}.default;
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

  home.packages = with pkgs; [
    meethook
    evenhub-simulator
    tailscale
  ];

  jeff.enableClaudeVoice = true;

  jeff.enableZvecGrep = true;
}
