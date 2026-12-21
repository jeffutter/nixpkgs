{
  lib,
  stdenvNoCC,
  fetchurl,
}:

# Baku: headless Blender for agents (`ba` CLI and daemon). The release tarball carries its
# own Blender engine (libbaku.dylib and datafiles), so nothing here depends on nixpkgs'
# Blender. `bin/update-baku` refreshes the version and hash.
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "baku";
  version = "0.7.4";

  src = fetchurl {
    url = "https://github.com/anomalyco/baku/releases/download/v${finalAttrs.version}/baku-${finalAttrs.version}-darwin-arm64.tar.xz";
    hash = "sha256-wjE+xvAKvieQoSrVShBU2/RM2Oz3iy2ozIvRyBobDEw=";
  };

  # Stripping or rewriting the Mach-O files would break upstream's code signature.
  dontFixup = true;

  # bin/ and lib/ stay side by side, where the binaries look for each other, and under
  # libexec so a profile does not merge the Blender tree into its own lib/.
  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec/baku $out/bin $out/share/skills
    cp -R bin lib $out/libexec/baku/
    ln -s $out/libexec/baku/bin/ba $out/bin/ba
    cp -R skills/baku $out/share/skills/baku

    # `ba update` installs a second copy under ~/.local/share, which would shadow this one.
    substituteInPlace $out/share/skills/baku/SKILL.md \
      --replace-fail "$(sed -n '/^\*\*Updates (CLI only):\*\*/,/^$/p' skills/baku/SKILL.md)" \
        '**Updates:** Nix installs this `ba`. Never run `ba update` or an install script.'
    runHook postInstall
  '';

  meta = {
    description = "Agent-first headless Blender: warm daemon and CLI, scripted in JavaScript";
    homepage = "https://github.com/anomalyco/baku";
    license = lib.licenses.gpl3Plus;
    mainProgram = "ba";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
