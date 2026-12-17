# Push new store paths to the homelab Attic cache. The token is in
# ~/.config/attic/config.toml, written once by `attic login`. The agent stays
# idle until that file exists.
{ config, pkgs, ... }:
let
  home = config.users.users.${config.system.primaryUser}.home;
in
{
  environment.systemPackages = [ pkgs.attic-client ];

  launchd.user.agents.attic-watch-store.serviceConfig = {
    ProgramArguments = [
      "${pkgs.attic-client}/bin/attic"
      "watch-store"
      "homelab"
    ];
    KeepAlive.PathState."${home}/.config/attic/config.toml" = true;
    ThrottleInterval = 30;
    StandardOutPath = "${home}/Library/Logs/attic-watch-store.log";
    StandardErrorPath = "${home}/Library/Logs/attic-watch-store.log";
  };
}
