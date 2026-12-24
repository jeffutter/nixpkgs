# Claude Duet, Anthropic's macOS desktop agent. Vendored from
# numtide/llm-agents.nix#14226. `bin/update-claude-duet` refreshes version, build
# and hash from the app's Sparkle feed.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:

let
  version = "1.261222";
  # Part of the download URL, and not derivable from the version.
  build = "51208940362";
in
stdenvNoCC.mkDerivation {
  pname = "claude-duet";
  inherit version;

  src = fetchurl {
    url = "https://downloads.claude.ai/claude-duet/mac/builds/${build}/AiboMac-${version}.zip";
    hash = "sha256-M7WQwcE2Zzgcm7JUIjZmqNo98V8keEat8eRFffiqWpE=";
  };

  nativeBuildInputs = [ unzip ];

  # Keep the extraction root instead of letting unpack cd into the .app.
  sourceRoot = ".";

  # Fixup would modify files sealed by Anthropic's code signature.
  dontFixup = true;

  # Aibo is the internal name; the upstream disk image installs it as Claude Duet.
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    cp -a Aibo.app "$out/Applications/Claude Duet.app"
    runHook postInstall
  '';

  meta = {
    description = "Desktop app for Claude Duet, Anthropic's proactive AI agent for work";
    homepage = "https://claude.com/product/claude-duet";
    license = lib.licenses.unfree;
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
