{ pkgs, ... }:

{
  imports = [
    ../../modules/darwin/common.nix
    ../../modules/darwin/attic-watch-store.nix
    ../../modules/common/cachix.nix
  ];

  homebrew.casks = [
    "calibre"
    "fastrawviewer"
    "nvidia-geforce-now"
    "reaper"
    "rustdesk"
    "steam"
  ];

  homebrew.masApps = {
    "GarageBand" = 682658836;
  };

  users.users.jeffutter = {
    name = "jeffutter";
    home = "/Users/jeffutter";
  };

  system.primaryUser = "jeffutter";
  nix.settings.trusted-users = [ "jeffutter" ];

  # Match existing Nix installation's GID
  ids.gids.nixbld = 30000;
}
