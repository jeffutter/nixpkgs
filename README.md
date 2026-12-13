# jeffutter's Nix Configuration

Nix flake managing user environments on NixOS and macOS (nix-darwin), with
home-manager as a module of each system configuration.

## Prerequisites

- [Nix](https://nixos.org/download) with flakes enabled
- On macOS: [nix-darwin](https://github.com/LnL7/nix-darwin) for system-level config

Enable flakes by adding to `/etc/nix/nix.conf` or `~/.config/nix/nix.conf`:
```
experimental-features = nix-flakes nix-command
```

## Setup

```bash
git clone git@github.com:jeffutter/nixpkgs.git ~/.config/home-manager
```

### Darwin
```
sudo nix --extra-experimental-features nix-command --extra-experimental-features flakes run nix-darwin/master#darwin-rebuild -- switch --flake ~/.config/home-manager#<config>
```

## Applying Configuration

The `~/bin/rebuild` script picks the right command and flake output for the
current machine:

```bash
~/bin/rebuild                  # autodetect
~/bin/rebuild personal         # force a specific config
~/bin/rebuild -- --show-trace  # pass flags through
```

On NixOS the config name is the short hostname. On macOS the hostname is not
reliable, so the config comes from `~/.config/darwin-host` if that file exists,
and otherwise from the username (`jeffery.utter` means `work`).

Or run the appropriate command manually:

**NixOS:**
```bash
sudo nixos-rebuild switch --flake ~/.config/home-manager#<config>
# e.g. zenbook or workstation
```

**macOS (nix-darwin):**
```bash
sudo darwin-rebuild switch --flake ~/.config/home-manager#<config>
# e.g. work, personal or mbp16
```

## Updating

`~/bin/update` pulls, updates all flake inputs, and refreshes the pinned
binary packages under `pkgs/`:

```bash
~/bin/update              # fetch updates
~/bin/rebuild             # apply them
```

## Hosts

| Host | Platform | Description |
|------|----------|-------------|
| `zenbook` | x86_64-linux (NixOS) | Asus Zenbook laptop with Hyprland and Niri |
| `workstation` | x86_64-linux (NixOS) | Linux workstation |
| `work` | aarch64-darwin (nix-darwin) | macOS work machine |
| `personal` | aarch64-darwin (nix-darwin) | macOS personal machine |
| `mbp16` | aarch64-darwin (nix-darwin) | 16" MacBook Pro, personal |
