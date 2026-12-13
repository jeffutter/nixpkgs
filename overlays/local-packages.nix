# Every directory under ./pkgs, as pkgs.local.<directory name>.
#
# A scope rather than top-level attributes: several names here (datadog-pup, thaw, pi-acp,
# claude-agent-acp) also exist in nixpkgs, and shadowing them would rebuild any nixpkgs
# package that depends on them. Inside the scope, callPackage fills a package's arguments
# from its siblings first (videowright gets tts-speech-skill), then from nixpkgs.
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
