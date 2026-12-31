# human-muscle-rig's released models in its own web viewer, and `muscle-rig`, which has
# headless Chromium draw poses as images and clips as videos.
#
# Upstream's Python/Blender pipeline is left out: it only makes the models, which each
# release already carries. `bin/update-human-muscle-rig` refreshes the version and hashes.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchurl,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpm,
  nodejs,
  makeWrapper,
  unzip,
  playwright-test,
  playwright-driver,
  ffmpeg,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "human-muscle-rig";
  version = "1.2.0";

  src = fetchFromGitHub {
    owner = "robin38n";
    repo = "human-muscle-rig";
    tag = "v${finalAttrs.version}";
    hash = "sha256-eq9Dj7SXC3GWqkGon8Y7Hxz8CD6lY0IrqQMPbr51Itw=";
  };

  # Each body comes in two archives, which upstream's tools/archives.mjs puts together again.
  models =
    lib.mapAttrsToList
      (
        archive: hash:
        fetchurl {
          url = "https://github.com/robin38n/human-muscle-rig/releases/download/v${finalAttrs.version}/human-muscle-rig-${archive}-${finalAttrs.version}.zip";
          inherit hash;
        }
      )
      {
        male = "sha256-Et9YzTGACD66Izl8MNtGpNJdFz5i87+JYkoHOln+aPg=";
        male-head-muscles = "sha256-gWK7ssyNYGNnHf0vgZ/ezJ8SLh28V9LBvp4e1yAkWBk=";
        female = "sha256-p8RMNeGwmRyyMTcxGIWNzSZy1tX+2lopKZRP7n/a2pc=";
        female-head-muscles = "sha256-XzelCVQbPLF8eOa01C3OeqVCDA2hMyIjxHt6PHyJQfg=";
      };

  pnpmWorkspaces = [ "@human-muscle-rig/viewer" ];
  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs)
      pname
      version
      src
      pnpmWorkspaces
      ;
    fetcherVersion = 5;
    hash = "sha256-Omh9JuWtRwoofNV/AzaD6blgivzYoYq4BDPP2Qsywf0=";
  };

  nativeBuildInputs = [
    makeWrapper
    nodejs
    pnpm
    pnpmConfigHook
    unzip
  ];

  buildPhase = ''
    runHook preBuild

    mkdir archives
    for zip in $models; do
      unzip -q -j "$zip" -d "archives/$(basename "$zip" .zip)"
    done
    node --input-type=module -e '
      import { existsSync, readdirSync } from "node:fs";
      import { sumsOf, unpack } from "./tools/archives.mjs";
      import { BODIES, filesOf } from "./tools/body.mjs";
      const folders = readdirSync("archives").map((name) => `archives/''${name}`);
      for (const id of BODIES)
        unpack(folders.filter((f) => existsSync(`''${f}/''${sumsOf(id)}`)), id, filesOf(id).release);
    '
    node tools/viewer-assets.mjs --publish
    pnpm --dir viewer build

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    share=$out/share/human-muscle-rig
    mkdir -p $share $out/libexec/node_modules
    cp -r viewer/dist $share/viewer
    cp -r docs schema LICENSE LICENSE-CC-BY NOTICE.md $share/

    cp ${./muscle-rig.mjs} $out/libexec/muscle-rig.mjs
    cp tools/serve.mjs $out/libexec/serve.mjs
    for name in playwright playwright-core; do
      ln -s ${playwright-test}/lib/node_modules/$name $out/libexec/node_modules/$name
    done
    makeWrapper ${lib.getExe nodejs} $out/bin/muscle-rig \
      --add-flags $out/libexec/muscle-rig.mjs \
      --set MUSCLE_RIG_SHARE $share \
      --set PLAYWRIGHT_BROWSERS_PATH ${playwright-driver.browsers} \
      ${lib.optionalString stdenvNoCC.hostPlatform.isLinux "--set PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS 1"} \
      --prefix PATH : ${lib.makeBinPath [ ffmpeg ]}

    skill=$out/share/skills/exercise-figure
    mkdir -p $out/share/skills
    cp -r ${./skill} $skill
    chmod -R u+w $skill
    substituteInPlace $skill/SKILL.md --replace-fail @skill@ $skill --replace-fail @share@ $share

    runHook postInstall
  '';

  meta = {
    description = "Rigged human muscle figure, with a CLI that draws exercise poses and clips";
    homepage = "https://github.com/robin38n/human-muscle-rig";
    license = with lib.licenses; [
      mit
      cc-by-40
    ];
    mainProgram = "muscle-rig";
    platforms = lib.platforms.darwin ++ lib.platforms.linux;
  };
})
