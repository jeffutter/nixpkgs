# Every directory under ./pkgs, as pkgs.local.<directory name>.
#
# A scope rather than top-level attributes: a name here can also exist in nixpkgs
# (datadog-pup does; ours is newer and captures its skills), and shadowing it would
# rebuild any nixpkgs package that depends on it. Inside the scope, callPackage fills a
# package's arguments from its siblings first (videowright gets tts-speech-skill), then
# from nixpkgs.
#
# lib.packagesFromDirectoryRecursive does the same walk, but expects pkgs/<name>/package.nix
# and would turn default.nix into pkgs.local.<name>.default.
inputs: final: prev:
let
  inherit (final) lib;
  # Skills whose source is a flake input rather than a fetcher in the package itself.
  extraArgs = {
    builderio-visual-skills.src = inputs.builderio-skills;
    epic-infographics-skill.src = inputs.epic-infographics;
  };
in
{
  local = lib.makeScope final.newScope (
    self:
    lib.mapAttrs (name: _: self.callPackage (../pkgs + "/${name}") (extraArgs.${name} or { })) (
      lib.filterAttrs (_: type: type == "directory") (builtins.readDir ../pkgs)
    )
  );
}
