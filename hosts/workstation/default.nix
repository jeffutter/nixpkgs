{
  config,
  modulesPath,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    (modulesPath + "/virtualisation/lxc-container.nix")
    ../../modules/nixos/common.nix
    ../../modules/common/cachix.nix
    ../../modules/common/i18n.nix
  ];
  networking.hostName = "workstation";
  nix.settings = {
    sandbox = false;
  };
  security.pam.services.sshd.allowNullPassword = true;
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PermitRootLogin = "yes";
      PasswordAuthentication = true;
      PermitEmptyPasswords = "yes";
    };
  };
  programs.mosh.enable = true;

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      1234
      1235
      3456 # even-terminal
      5173 # vite
      8000
      8001
      8002
      8003
      8080
    ];
    allowedUDPPortRanges = [
    ];
  };
  networking = {
    dhcpcd.enable = false;
    useDHCP = false; # eth0 is managed by systemd-networkd below
    useHostResolvConf = false;
  };

  systemd.network = {
    enable = true;
    networks."50-eth0" = {
      matchConfig.Name = "eth0";
      networkConfig = {
        DHCP = "ipv4";
        IPv6AcceptRA = true;
      };
      linkConfig.RequiredForOnline = "routable";
    };
  };

  users.users.jeffutter = {
    isNormalUser = true;
    description = "Jeffery Utter";
    extraGroups = [
      "wheel"
    ];
    shell = pkgs.fish;
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGRSPQqrbR3xi5akobXm7C1D0Nh/O4CFF8FBzefHJ2ia jeff@jeffutter.com" # Zenbook
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFdcZzshajKcShGRcADGbH2V3Dzjv+C65imbg2/B6gkh jeffery.utter" # Work
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDFkj8dAsJdep7a3LWx2mETXV5OXzoPVXcPU3e3zCoUhCqmMhB8hdCwMJjLXYfbinujAe7idPwWB0BPywrVHjaQBxSSRtLVdzCMBKBCrblAig/KXF9y96crtAH/Z4lk8Xmh1hEMDFTIHrAfNgXNKQccNUB9z77jFUjJEypSksUc/2A3a0aWJWkBvALsYiYQ5vBDyGPHr6WGr3+fVNZMtWcjx3rRJHF00c48NXLOLTsqRcHYYJt4q2xzFnPCjr+r+iaUqodu30edu9KlJlO4kQZszlQCHz42o7NWSs1qglTr5FbsCZdQnUPGSLXCFsNQ1KGLxGFoMdshTEsaS8iMUSYT jeffutter" # Workstation
    ];
  };

  # home-manager.users.jeffutter is configured via flake.nix

  programs.fish.enable = true;

  environment.systemPackages = with pkgs; [
    git
    vim
    file
    ripgrep
  ];
  # Push new store paths to the homelab Attic cache. The token is in
  # ~/.config/attic/config.toml, written once by `attic login`.
  systemd.services.attic-watch-store = {
    description = "Push new store paths to the Attic cache";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/home/jeffutter/.config/attic/config.toml";
    environment.HOME = "/home/jeffutter";
    serviceConfig = {
      User = "jeffutter";
      ExecStart = "${pkgs.attic-client}/bin/attic watch-store homelab";
      Restart = "on-failure";
      RestartSec = "30s";
    };
  };

  system.stateVersion = "25.05";
}
