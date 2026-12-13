{
  pkgs,
  config,
  ...
}:

{
  imports = [
    ../../modules/home/languages/elixir.nix
    ../../modules/home/languages/rust.nix
    ../../modules/home/languages/python.nix
    ../../modules/home/languages/javascript.nix
    ../../modules/home/languages/ai.nix
  ];

  home.packages = with pkgs; [
    _1password-cli
    perl
    local.actual-cli
    local.windmill-cli
    todoist-cli
  ];

  programs.ghostty = {
    enable = false;
  };

  programs.ssh.extraOptionOverrides.identityFile = "~/.ssh/id_ed25519";

  # Disable GTK/dconf targets for headless LXC container
  stylix.targets.gtk.enable = false;
  dconf.enable = false;
}
