{
  pkgs,
  config,
  inputs,
  ...
}:

let
  meethook = inputs.meethook.packages.${pkgs.stdenv.hostPlatform.system}.default;
  evenhub-simulator = pkgs.callPackage ../../pkgs/evenhub-simulator { };
in
{
  imports = [
    ../../modules/home/languages/elixir.nix
    ../../modules/home/languages/rust.nix
    ../../modules/home/languages/python.nix
    ../../modules/home/languages/javascript.nix
    ../../modules/home/languages/ai.nix
  ];

  home.file.".ssh/allowed_signers".text = ''
    jeff@jeffutter.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFdcZzshajKcShGRcADGbH2V3Dzjv+C65imbg2/B6gkh
  '';

  programs.git.settings = {
    user.email = "jeff@jeffutter.com";
    gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
  };

  programs.ssh.extraOptionOverrides.identityFile = "~/.ssh/id_rsa";

  home.packages = with pkgs; [
    meethook
    evenhub-simulator
    tailscale
  ];

  programs.claude-code.settings.model = "sonnet";

  jeff.enableClaudeVoice = true;

  jeff.enableZvecGrep = true;
}
