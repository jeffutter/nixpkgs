# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This is a Nix home-manager configuration repository that manages user environments across multiple systems (Linux workstations, macOS, and different machine profiles). The configuration uses Nix flakes with home-manager and nix-darwin to declaratively manage dotfiles, packages, and services.

## Common Commands

### Building and Switching
- `~/bin/rebuild` - Rebuild this machine (`nixos-rebuild` on NixOS,
  `darwin-rebuild` on macOS). Takes an optional config name; autodetects
  otherwise.
- `nixfmt **/*.nix` - Format all Nix files (nixfmt 1.x is the RFC-style
  formatter; there is no separate `nixfmt-rfc-style`)
- `nix-collect-garbage --delete-older-than 7d` - Clean Nix store

### Upgrading
- `~/bin/update` - Pulls, runs `nix flake update`, and refreshes the packages
  under `pkgs/`: through `nix-update` where it can (the list in `bin/update`),
  otherwise through that package's `bin/update-<name>` script. Follow with
  `~/bin/rebuild` to apply.

## Local packages

Each directory `pkgs/<name>/default.nix` is `pkgs.local.<name>` in every
module (`overlays/local-packages.nix`), and `packages.<system>.<name>` in the
flake outputs, which the colmena repo consumes. Use `pkgs.local.<name>`, never
`callPackage ../../pkgs/<name>`. A package's arguments are filled from its
siblings in `pkgs/` first, then from nixpkgs.

## AI tooling

`modules/home/ai/` configures the coding agents. `default.nix` holds the
`jeff.*` options and what every harness shares (agent context, endpoints, MCP
servers, moshi-hook); `claude.nix`, `pi.nix` and `herdr.nix` hold one tool
each; `skills.nix` holds the skills not tied to one of them. The assets they
read (skills, hooks, context docs, pi extensions) sit beside them.

## Hosts

Each host has `default.nix` (system config) and `home.nix` (user config):

- `zenbook` — Asus Zenbook laptop, NixOS + Hyprland
- `workstation` — Linux workstation, NixOS
- `work` — macOS work machine, nix-darwin
- `personal` — macOS personal machine, nix-darwin
- `mbp16` - 16" MacBook Pro, personal, nix-darwin
