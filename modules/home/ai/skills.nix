{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:

# Claude Code skills (pi reads them from ~/.claude/skills too), the CLIs they
# drive, and the EGM agents. Skills tied to one harness or tool live with it:
# herdr.nix, pi.nix, claude.nix (talk, worktrunk) and default.nix (moshi, zg).
let
  agent-browser = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.agent-browser;
  agent-slack = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.agent-slack;
  stop-slop = inputs.stop-slop;
  humanizer = inputs.humanizer;
  kami = inputs.kami;
  apollo_skills = inputs.apollo_skills;
  # apollo_skills ships client SDKs (apollo-client/ios/kotlin), agent tooling
  # (apollo-mcp-server), and meta (skill-creator) alongside the server/federation
  # skills that are actually relevant to Jeff's work -- keep only the latter
  # rather than pulling in the whole upstream skills/ tree.
  apolloSkillsWanted = [
    "apollo-federation"
    "apollo-router"
    "apollo-server"
    "graphql-operations"
    "graphql-schema"
    "rover"
    "rust-best-practices"
  ];
  ast-grep-skill = inputs.ast-grep-skill;
  matt-pocock-skills = inputs.matt-pocock-skills;
  excalidraw-diagram-skill = inputs.excalidraw-diagram-skill;
  diagram-design-skill = inputs.diagram-design-skill;
  # The upstream skill renders diagrams to PNG (for visual self-validation) via a
  # `uv sync` + `playwright install chromium` flow that needs network access and a
  # first-time setup step. Replace it with a Nix-provided renderer: Python with the
  # Playwright package plus a version-matched Chromium, wrapped so the agent just
  # calls `references/render <file.excalidraw>` with no setup.
  excalidraw-python = pkgs.python3.withPackages (ps: [ ps.playwright ]);
  excalidraw-diagram-skill-wrapped =
    pkgs.runCommand "excalidraw-diagram-skill" { nativeBuildInputs = [ pkgs.makeWrapper ]; }
      ''
              cp -r ${excalidraw-diagram-skill} $out
              chmod -R u+w $out

              makeWrapper ${excalidraw-python}/bin/python3 $out/references/render \
                --set PLAYWRIGHT_BROWSERS_PATH ${pkgs.playwright-driver.browsers} \
                --set PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS 1 \
                --add-flags $out/references/render_excalidraw.py

              # Pin the Excalidraw library the render template loads from esm.sh. The
              # unpinned "latest" resolves to a build that externalizes a transitive dep
              # (@braintree/sanitize-url) to a URL that 404s, breaking every render; a
              # pinned version bundles it inline.
              substituteInPlace $out/references/render_template.html \
                --replace-fail \
                  '@excalidraw/excalidraw?bundle' \
                  '@excalidraw/excalidraw@0.18.0?bundle'

              substituteInPlace $out/SKILL.md \
                --replace-fail \
                  'cd .claude/skills/excalidraw-diagram/references && uv run python render_excalidraw.py <path-to-file.excalidraw>' \
                  '~/.claude/skills/excalidraw-diagram/references/render <path-to-file.excalidraw>'

              substituteInPlace $out/SKILL.md \
                --replace-fail \
                  'cd .claude/skills/excalidraw-diagram/references
        uv sync
        uv run playwright install chromium' \
                  '# Preinstalled via Nix (home-manager) — no setup required.
        # references/render bundles Python, Playwright, and a matching Chromium.'
      '';
  epicInfographicsSkill = pkgs.local.epic-infographics-skill;
  agent-native = pkgs.local.agent-native;
  builderioVisualSkills = pkgs.local.builderio-visual-skills;
  videowright = pkgs.local.videowright;
  yue2SongSkill = pkgs.local.yue2-song-skill;
  songCoverSkill = pkgs.local.song-cover-skill;
  ttsSpeechSkill = pkgs.local.tts-speech-skill;
  flashheadVideoSkill = pkgs.local.flashhead-video-skill;
  sttTranscribeSkill = pkgs.local.stt-transcribe-skill;
  narratedVideoSkill = pkgs.local.narrated-video-skill;
  narratedPresentationSkill = pkgs.local.narrated-presentation-skill;
  comfyuiSkills = pkgs.local.comfyui-skills;
  the-elements-of-style = inputs.the-elements-of-style;
  # nixpkgs' todoist-cli ships only the `td` binary, not a static skill file;
  # v1.75.2+ generates SKILL.md on demand from bundled content. Call the
  # generator directly rather than `td skill install`: the full CLI entrypoint
  # makes a startup network call that hangs under the Nix build sandbox.
  todoist-cli-skill = pkgs.runCommand "todoist-cli-skill" { } ''
    mkdir -p $out
    ${pkgs.nodejs}/bin/node --input-type=module -e '
      import { generateSkillFile } from "${pkgs.todoist-cli}/lib/node_modules/@doist/todoist-cli/dist/lib/skills/create-installer.js";
      import { writeFileSync } from "node:fs";
      writeFileSync(process.env.out + "/SKILL.md", generateSkillFile());
    '
  '';

  # EGM's skills and agents name their resources through ${CLAUDE_PLUGIN_ROOT}, which only
  # a plugin install fills in. Bake the store path in so they work as plain skills and agents.
  egmRoot = pkgs.runCommand "egm-root" { } ''
    cp -r ${inputs.egm} $out
    chmod -R u+w $out
    find $out/skills $out/.claude-plugin/agents $out/docs -name '*.md' \
      -exec sed -i 's|\''${CLAUDE_PLUGIN_ROOT}|'"$out"'|g' {} +
  '';
  cairn = inputs.cairn.packages.${pkgs.stdenv.hostPlatform.system}.default;
  cairn-skill = inputs.cairn.packages.${pkgs.stdenv.hostPlatform.system}.skill;
  cairn-herdr-mod = inputs.cairn.packages.${pkgs.stdenv.hostPlatform.system}.herdr-mod;
  scree = inputs.scree.packages.${pkgs.stdenv.hostPlatform.system}.default;
  scree-skill = inputs.scree.packages.${pkgs.stdenv.hostPlatform.system}.skill;
  scree-herdr-mod = inputs.scree.packages.${pkgs.stdenv.hostPlatform.system}.herdr-mod;
  esker = inputs.esker.packages.${pkgs.stdenv.hostPlatform.system}.default;
  esker-skill = inputs.esker.packages.${pkgs.stdenv.hostPlatform.system}.skill;
in

{
  home.packages = [
    agent-browser
    agent-native
    videowright
    # The videowright skill runs ffmpeg and ffprobe itself to build audio.
    pkgs.ffmpeg
    cairn
    scree
    esker
  ];

  programs.claude-code.agents = {
    egm-bootstrap-orchestrator = "${egmRoot}/.claude-plugin/agents/bootstrap_orchestrator.md";
    egm-codebase-details = "${egmRoot}/.claude-plugin/agents/codebase_details.md";
    egm-comprehension = "${egmRoot}/.claude-plugin/agents/comprehension.md";
    egm-design = "${egmRoot}/.claude-plugin/agents/design_critic.md";
    egm-implementation-readiness = "${egmRoot}/.claude-plugin/agents/implementation_readiness.md";
    egm-inventive-catalyst = "${egmRoot}/.claude-plugin/agents/inventive_catalyst.md";
    egm-structural = "${egmRoot}/.claude-plugin/agents/structural.md";
    egm-style = "${egmRoot}/.claude-plugin/agents/style.md";
    egm-synthesizer = "${egmRoot}/.claude-plugin/agents/synthesizer.md";
    egm-zoom-out = "${egmRoot}/.claude-plugin/agents/zoom_out.md";
  };

  programs.claude-code.skills = {
    domain-modeling = "${matt-pocock-skills}/skills/engineering/domain-modeling";
    grill-me = "${matt-pocock-skills}/skills/productivity/grill-me";
    grill-with-docs = "${matt-pocock-skills}/skills/engineering/grill-with-docs";
    grilling = "${matt-pocock-skills}/skills/productivity/grilling";
    handoff = "${matt-pocock-skills}/skills/productivity/handoff";
    research = "${matt-pocock-skills}/skills/engineering/research";
    prototype = "${matt-pocock-skills}/skills/engineering/prototype";
    to-spec = "${matt-pocock-skills}/skills/engineering/to-spec";
    to-tickets = "${matt-pocock-skills}/skills/engineering/to-tickets";
    wayfinder = "${matt-pocock-skills}/skills/engineering/wayfinder";

    acli = ./skills/acli;
    archify = "${inputs.archify}/archify";
    archify-pr = "${inputs.archify}/archify-pr";
    actual-cli = ./skills/actual-cli;
    agent-browser = "${agent-browser}/share/agent-browser/skills/agent-browser";
    agent-slack = "${agent-slack}/share/skills/agent-slack/agent-slack";
    ast-grep = "${ast-grep-skill}/ast-grep/skills/ast-grep";
    scree-execute = ./skills/scree-execute;
    scree-planner = ./skills/scree-planner;
    brainstorming = ./skills/brainstorming;
    cairn = "${cairn-skill}";
    scree = "${scree-skill}";
    explainer = "${esker-skill}";
    character-lora-training = ./skills/character-lora-training;
    diagram-design = "${diagram-design-skill}/skills/diagram-design";
    diff-explanation-core = ./skills/diff-explanation-core;
    egm-bootstrap = "${egmRoot}/skills/egm-bootstrap";
    egm-brainstorm = "${egmRoot}/skills/egm-brainstorm";
    egm-draft = "${egmRoot}/skills/egm-draft";
    egm-drift-report = "${egmRoot}/skills/egm-drift-report";
    egm-lite = "${egmRoot}/skills/egm-lite";
    egm-resolve = "${egmRoot}/skills/egm-resolve";
    egm-review = "${egmRoot}/skills/egm-review";
    egm-review-loop = "${egmRoot}/skills/egm-review-loop";
    elixir = ./skills/elixir;
    epic-infographics = "${epicInfographicsSkill}";
    excalidraw-diagram = "${excalidraw-diagram-skill-wrapped}";
    explain-diff-html = ./skills/explain-diff-html;
    explain-diff-markdown = ./skills/explain-diff-markdown;
    explain-pr-body = ./skills/explain-pr-body;
    explain-diff-video = ./skills/explain-diff-video;
    graphql-schema-html = ./skills/graphql-schema-html;
    humanizer = "${humanizer}";
    hunk-review = "${pkgs.hunk}/skills/hunk-review";
    kami = "${kami}/skills/kami";
    maintainer-review = ./skills/maintainer-review;
    pr-preflight = ./skills/pr-preflight;
    rebase = ./skills/rebase;
    review-pi-work = ./skills/review-pi-work;
    skill-critic = ./skills/skill-critic;
    software-design = ./skills/software-design;
    stop-slop = "${stop-slop}";
    todoist-cli = "${todoist-cli-skill}";
    videowright = "${videowright}/lib/node_modules/videowright/skill";
    visual-plan = "${builderioVisualSkills}/visual-plan";
    visual-recap = "${builderioVisualSkills}/visual-recap";
    voice-dna = ./skills/voice-dna;
    voice-dna-creator = ./skills/voice-dna-creator;
    writing-clearly-and-concisely = "${the-elements-of-style}/skills/writing-clearly-and-concisely";
    yue2-song = "${yue2SongSkill}";
    song-cover = "${songCoverSkill}";
    tts-speech = "${ttsSpeechSkill}";
    flashhead-video = "${flashheadVideoSkill}";
    stt-transcribe = "${sttTranscribeSkill}";
    narrated-video = "${narratedVideoSkill}";
    narrated-presentation = "${narratedPresentationSkill}";
    comfyui-remote = "${comfyuiSkills}/comfyui-remote";
  }
  // lib.optionalAttrs config.jeff.enableApolloSkills (
    builtins.listToAttrs (
      map
        (name: {
          inherit name;
          value = apollo_skills + "/skills/${name}";
        })
        (
          builtins.filter (
            name:
            (builtins.readDir (apollo_skills + "/skills")).${name} == "directory"
            && builtins.elem name apolloSkillsWanted
          ) (builtins.attrNames (builtins.readDir (apollo_skills + "/skills")))
        )
    )
  );
}
