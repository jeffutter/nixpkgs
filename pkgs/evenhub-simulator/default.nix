{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  version = "0.9.5";

  # The npm package @evenrealities/evenhub-simulator is only a node launcher
  # that resolves a per-platform package, @evenrealities/sim-<platform>-<arch>.
  # That package holds the real prebuilt native binary, so we fetch it directly
  # and skip node. `bin/update-evenhub-simulator` refreshes the version and
  # these hashes. Only the darwin builds are wired up; the Linux packages exist
  # upstream but nothing here uses them.
  sources = {
    "aarch64-darwin" = {
      url = "https://registry.npmjs.org/@evenrealities/sim-darwin-arm64/-/sim-darwin-arm64-${version}.tgz";
      hash = "sha256-CDgQ8z9tNO0kSCI/0LiU9FNFMNIZq/toDFgLh3mgvjs=";
    };
    "x86_64-darwin" = {
      url = "https://registry.npmjs.org/@evenrealities/sim-darwin-x64/-/sim-darwin-x64-${version}.tgz";
      hash = "sha256-cGjXSzx+7/GlHPBpcRTZiRojBSEVGqAUefErkb+RdDk=";
    };
  };
in
stdenvNoCC.mkDerivation {
  pname = "evenhub-simulator";
  inherit version;

  src = fetchurl (
    sources.${stdenvNoCC.hostPlatform.system}
      or (throw "evenhub-simulator: unsupported system ${stdenvNoCC.hostPlatform.system}")
  );

  # npm tarballs unpack into package/.
  sourceRoot = "package";

  # Stripping would invalidate the binary's code signature.
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/evenhub-simulator "$out/bin/evenhub-simulator"
    runHook postInstall
  '';

  meta = {
    description = "Simulator for Even Realities EvenHub glasses apps";
    homepage = "https://www.npmjs.com/package/@evenrealities/evenhub-simulator";
    license = lib.licenses.mit;
    mainProgram = "evenhub-simulator";
    platforms = lib.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
