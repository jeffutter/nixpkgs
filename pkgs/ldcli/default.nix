{
  lib,
  stdenvNoCC,
  fetchurl,
  gnutar,
  gzip,
}:

let
  version = "4.0.2";

  # ldcli is not in nixpkgs, so we repackage the upstream prebuilt Go release
  # binaries. `bin/update-ldcli` refreshes the version and these hashes.
  sources = {
    "aarch64-darwin" = {
      url = "https://github.com/launchdarkly/ldcli/releases/download/v${version}/ldcli_${version}_darwin_arm64.tar.gz";
      hash = "sha256-tc005EKnalyLFDIlwFriDbPbhajYgZpUnr9ffx6YpKg=";
    };
    "x86_64-darwin" = {
      url = "https://github.com/launchdarkly/ldcli/releases/download/v${version}/ldcli_${version}_darwin_amd64.tar.gz";
      hash = "sha256-ymMVZEDNd0L6dmOUr8UyMgLAKFq5e34Kuo9rRRGYZOo=";
    };
    "aarch64-linux" = {
      url = "https://github.com/launchdarkly/ldcli/releases/download/v${version}/ldcli_${version}_linux_arm64.tar.gz";
      hash = "sha256-/sp52qHmu3wCc6jCqCVNJ98KKzo70aRSTW+10TXgsLQ=";
    };
    "x86_64-linux" = {
      url = "https://github.com/launchdarkly/ldcli/releases/download/v${version}/ldcli_${version}_linux_amd64.tar.gz";
      hash = "sha256-jEbvSDDSw/42C42sqWkcBDyT/4MsPMpQjniaw2X1ZlM=";
    };
  };
in
stdenvNoCC.mkDerivation {
  pname = "ldcli";
  inherit version;

  src = fetchurl (
    sources.${stdenvNoCC.hostPlatform.system}
      or (throw "ldcli: unsupported system ${stdenvNoCC.hostPlatform.system}")
  );

  dontUnpack = true;

  nativeBuildInputs = [
    gnutar
    gzip
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    tar -xzf "$src" -C "$out/bin" ldcli
    chmod +x "$out/bin/ldcli"
    runHook postInstall
  '';

  meta = {
    description = "LaunchDarkly CLI for managing feature flags, projects and environments";
    homepage = "https://github.com/launchdarkly/ldcli";
    license = lib.licenses.asl20;
    mainProgram = "ldcli";
    platforms = lib.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
