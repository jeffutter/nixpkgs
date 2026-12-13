{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:

# pi (pi.dev): the wrapped CLI, its extensions, settings, models and MCP config.
let
  pi-acp = pkgs.local.pi-acp;
  moshi-hook = pkgs.local.moshi-hook;
  endpoints = config.jeff.endpoints;
  # litellm-home's reasoning-capable models only accept these three effort values —
  # everything else (off, minimal, high, max) is clamped/hidden by pi rather than sent upstream.
  reasoningThinkingLevelMap = {
    off = null;
    minimal = null;
    low = "low";
    medium = "medium";
    high = null;
    xhigh = "xhigh";
    max = null;
  };
  inklingPiLevels = [
    "minimal"
    "low"
    "medium"
    "high"
    "xhigh"
    "max"
  ];
  # Effort is part of the model id (qwen4-35b-a3b:<level>) on LiteLLM.
  qwen4Levels = [
    "none"
    "low"
    "high"
    "xhigh"
  ];
  basePi = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi;
  pi = pkgs.symlinkJoin {
    name = "pi";
    buildInputs = [ pkgs.makeWrapper ];
    paths = [ basePi ];
    postBuild = ''
      wrapProgram $out/bin/pi \
        --set NPM_CONFIG_PREFIX ${config.home.homeDirectory}/.pi/npm/ \
        --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.nodejs_latest ]} \
        --run 'case "$1" in install|remove|uninstall|update|list|config|-h|--help|-v|--version) ;; *) if [ -z "$LITELLM_KEY" ] && command -v op > /dev/null 2>&1; then op whoami > /dev/null 2>&1 || eval "$(op signin)"; LITELLM_KEY="$(op read '"'"'op://Private/litellm-pi/notesPlain'"'"')" && export LITELLM_KEY; fi ;; esac'
    '';
  };

  # llm-agents.nix's `pi` package derivation deliberately deletes `$out/lib`
  # after compiling the standalone binary (all modules are embedded in it),
  # so there's no npm-style dist+node_modules tree left in the store to
  # symlink for the `@earendil-works/pi-coding-agent` peer below (see that
  # symlink's comment). `useBun = false` is that derivation's own switch for
  # building the plain Node entry point instead: it skips the bun-compile
  # preInstall, the lib-deleting postInstall, and the rcodesign postFixup all
  # at once, leaving buildNpmPackage's default install phase to land a real
  # `lib/node_modules/@earendil-works/pi-coding-agent` in the store, complete
  # with its resolved node_modules. Those matter here: pi-continue's
  # dist/core/compaction/*.js transitively imports several of
  # pi-coding-agent's own npm deps (cross-spawn, diff, chalk, ...) at
  # module-load time, so a bare copy of `dist/` alone isn't enough -- Node's
  # resolver needs those deps sitting in an ancestor node_modules too.
  #
  # Prefer this over clearing phases with overrideAttrs: that has to be kept
  # in sync by hand every time upstream adds a phase to the bun path, and it
  # already broke once when postFixup's rcodesign step appeared and tried to
  # sign a libexec/pi/pi this build never produces.
  piCodingAgentDist =
    (basePi.override { useBun = false; }) + "/lib/node_modules/@earendil-works/pi-coding-agent";

  # Teaches Claude Code to write pi skills (SKILL.md) and pi extensions
  # (TypeScript). Rather than hand-transcribing pi's skill/extension format into
  # this repo -- which would silently drift out of sync every time pi's API
  # changes -- bundle the docs and example extensions straight out of
  # piCodingAgentDist, so this skill always reflects whatever pi version
  # `inputs.llm-agents` is pinned to. The only sync step is bumping that input.
  pi-authoring-skill = pkgs.runCommand "pi-authoring-skill" { } ''
        mkdir -p $out/references
        cp ${piCodingAgentDist}/docs/skills.md $out/references/skills.md
        cp ${piCodingAgentDist}/docs/extensions.md $out/references/extensions.md
        cp ${piCodingAgentDist}/docs/sdk.md $out/references/sdk.md
        cp -r ${piCodingAgentDist}/examples/extensions $out/references/example-extensions
        cp -r ${piCodingAgentDist}/examples/sdk $out/references/example-sdk
        chmod -R u+w $out

        cat > $out/SKILL.md <<'SKILLEOF'
    ---
    name: pi-authoring
    description: >-
      Write, edit, or debug skills, extensions, or SDK code for pi, the
      pi.dev/earendil-works coding agent. Covers SKILL.md files under .pi/skills,
      ~/.pi/agent/skills, or a pi package's skills/ directory, and TypeScript
      extensions under .pi/extensions or ~/.pi/agent/extensions. Use when the user
      asks to create, modify, or debug a pi skill or extension, or asks how they work.
    ---

    The end state is a pi file that matches the installed pi version. The
    `references/` files in this skill's directory document that version.

    1. Read the references for the task type.
       - Skill: read `references/skills.md`. pi uses the Agent Skills `SKILL.md`
         format Claude Code uses; that file lists pi's discovery paths and name rules.
       - Extension: read `references/extensions.md`, then
         `references/example-extensions/README.md`. Open the 2-3 closest examples.
       - SDK code (`@earendil-works/pi-coding-agent` imported as a library): read
         `references/sdk.md`, then `references/example-sdk/README.md`. Open the
         closest examples.
    2. Write the file using only APIs shown in those references. Memorized pi APIs
       are often outdated.
    SKILLEOF
  '';
in

{
  home.packages = [
    pi
    pi-acp
  ];

  # moshi-hook's pi extension: same "reproduced declaratively" situation as
  # herdr above, except there's no source tree to point at -- the file is
  # rendered by the moshi-hook binary itself, so it's captured at build time
  # instead (see pkgs/moshi-hook's passthru.agentConfigs). The corresponding
  # Claude Code hooks are spliced into programs.claude-code.settings.hooks
  # below via moshiClaudeHooks.
  home.file.".pi/agent/extensions/moshi-hooks.ts".source =
    "${moshi-hook.passthru.agentConfigs}/pi-extension.ts";

  # ralph-scree: the scree inner loop (`/ralph-scree`), the tracker-port of the backlog loop
  # above. Deliberately its own copy of the worker/liveness machinery rather than shared code,
  # so porting carried no risk to the running backlog loop; consolidate the two watchdogs if
  # both stay in use (see the file header).
  home.file.".pi/agent/extensions/ralph-scree/index.ts".source = ./pi-extensions/ralph-scree/index.ts;

  # talus: the outer loop around ralph-scree (`/talus SCR-1 SCR-2 --concurrency 2`). For each
  # ticket it makes a worktrunk worktree named after the ticket, moves the ticket and its
  # subtasks there with `scree move`, opens a Herdr space whose terminal is a child of this
  # session, and starts `pi` inside it running /ralph-scree. Merging back to main is not
  # implemented on purpose -- watch a few runs before deciding what shipping looks like.
  # A launched session inherits only the herdr-core environment, which has no LITELLM_KEY, so
  # it sources ~/.config/talus/env.sh (mode 600) before exec'ing pi; keep the export there
  # rather than in a command line, since argv lands on the worker's screen and in its log.
  home.file.".pi/agent/extensions/talus/index.ts".source = ./pi-extensions/talus/index.ts;
  # How to run it, what each step does, and what is deliberately missing (merge-back).
  home.file.".pi/agent/extensions/talus/README.md".source = ./pi-extensions/talus/README.md;

  # herdr-session-label: records the session id and file as labels on the herdr terminal.
  # The Claude Code half is herdrSessionLabelHook, wired into SessionStart and SessionEnd.
  home.file.".pi/agent/extensions/herdr-session-label.ts".source =
    ./pi-extensions/herdr-session-label.ts;

  # clear-alias: aliases /clear to /new. Same "promoted to load globally"
  # situation as ralph above -- source lives at ./pi-extensions/clear-alias.ts
  # and is edited in place in this repo going forward.
  home.file.".pi/agent/extensions/clear-alias.ts".source = ./pi-extensions/clear-alias.ts;

  # project-claude-skills: pi only discovers .pi/skills and .agents/skills per
  # project; this adds <repo>/.claude/skills (cwd up to the git root) when the
  # project is trusted.
  home.file.".pi/agent/extensions/project-claude-skills.ts".source =
    ./pi-extensions/project-claude-skills.ts;

  # thinking-router: picks the thinking level per prompt with the Jev
  # classifier (decider-4b), restoring pi's level after each run. Metrics go
  # to ~/.pi/agent/thinking-router/decisions.jsonl and optional overrides are
  # read from ~/.pi/agent/thinking-router.json, both outside this store path.
  home.file.".pi/agent/extensions/thinking-router.ts".text =
    builtins.replaceStrings [ "@deciderApi@" ] [ "${endpoints.deciderApi}/v1" ]
      (builtins.readFile ./pi-extensions/thinking-router.ts);

  # command-history: cross-session command history for pi's editor (up/down
  # arrow recall across sessions), mirroring Claude Code's behavior. Same
  # "promoted to load globally" situation as ralph above -- source lives at
  # ./pi-extensions/command-history and is edited in place in this repo
  # going forward. Its state (command-history.json) is written to
  # ~/.pi/agent/, not anywhere under this store path, so this symlink being
  # read-only is fine.
  # The whole directory is one store path so index.ts's relative imports
  # (./history-manager, ./history-editor) resolve beside it. Per-file entries
  # become separate store paths (hm_index.ts etc.) and the imports break.
  home.file.".pi/agent/extensions/command-history".source = ./pi-extensions/command-history;

  # pi-permission-system's global config (its permission rules) -- edited in
  # place at ./pi-extensions/pi-permission-system/config.json going
  # forward rather than imperatively at ~/.pi/agent/extensions/pi-permission-system/config.json.
  home.file.".pi/agent/extensions/pi-permission-system/config.json".source =
    ./pi-extensions/pi-permission-system/config.json;

  # pi-lens: disable lazy tool activation so ast_grep_* and lsp_navigation are
  # active from the first turn instead of requiring a pi_lens_activate_tools
  # call. Headless ralph workers never make that call, so on the default lazy
  # setting these tools go entirely unused and workers fall back to blind
  # whole-file reads on large source files. Costs a slightly longer tool list
  # every turn in exchange for the tools actually being reachable.
  # Backlog.md stores its task and document bodies as markdown whose comment
  # fences are `author:` / `created:` / `---`. markdownlint parses that `---`
  # as a setext heading underline, so the line above it becomes a heading and
  # `markdownlint-cli2 --fix` rewrites stored data: strips trailing punctuation
  # off comment headers (MD026), inserts blanks around "fences", and relabels
  # the walking-skeleton spec's user-story lists, which are numbered
  # continuously on purpose because those numbers are references.
  #
  # pi-lens runs `--fix` for any fixable finding in the file, and its own
  # allowlist of deterministically-fixable rules (MD029 is absent from it)
  # gates only what gets *reported*, not what the rewrite applies. So one
  # stray blank-line warning in a ticket is enough to renumber stories nobody
  # touched. Those files are Backlog's storage format rather than prose a
  # linter should own, so exclude them from every scan, autofix included.
  # Verified in dist: written paths reach the fix pipeline through
  # isPathIgnoredByProject, which honours these globs.
  home.file.".pi-lens/config.json".text = builtins.toJSON {
    tools.lazy = false;
    ignore = [ "backlog/**" ];
  };

  # pi-intercom: inboundTrigger defaults to "always", meaning every message a
  # headless ralph worker sends via intercom hands whichever session receives it a
  # brand-new agent turn -- not an inert transcript entry the orchestrator can read
  # and move past. Ralph's whole "don't reply to workers" system-prompt guidance
  # (pi-extensions/ralph/index.ts, ORCHESTRATOR_ROLE_GUIDANCE) assumes the opposite:
  # a routine ping sits in context for the next real turn and never starts one of
  # its own. Confirmed live 2026-09-24: with this key missing from
  # ~/.pi/agent/intercom/config.json (silently falling back to "always"), the
  # orchestrator was handed a fresh turn on every worker ping and, faced with a
  # message addressed to it, went and investigated the worker's ticket in parallel
  # and replied with unsolicited findings -- both of which the system prompt
  # explicitly says not to do. No amount of prompt wording fixes a model that is
  # being given a turn expressly because a message just arrived for it; "replies"
  # stops a routine `send` ping from ever reaching that point. Declared here rather
  # than left as the hand-edited file it was, so a fresh machine doesn't silently
  # regress to "always" and reproduce this.
  #
  # brokerCommand/brokerArgs: the default broker invocation is `npx --no-install
  # tsx`, which resolves "tsx" by walking up from the broker process's own working
  # directory -- but the broker can be spawned from any project's cwd, none of
  # which have tsx installed (it lives only under ~/.pi/agent/npm/node_modules,
  # where pi installs each extension's own dependencies). Invoking tsx's cli.mjs
  # directly by absolute path sidesteps that resolution entirely.
  home.file.".pi/agent/intercom/config.json".text = builtins.toJSON {
    brokerCommand = "node";
    brokerArgs = [
      "${config.home.homeDirectory}/.pi/agent/npm/node_modules/tsx/dist/cli.mjs"
    ];
    inboundTrigger = "replies";
  };

  # pi-continue (and other extensions) declare @earendil-works/pi-coding-agent
  # as a peerDependency, resolved at runtime via `import.meta.resolve` followed
  # by a direct file read of dist/core/compaction/*.js relative to that resolved
  # path. Extensions live under ~/.pi/agent/npm{,2,3}/node_modules, which pi
  # manages itself via `npm install` against its own package-lock.json -- that
  # peer is never installed there since it isn't a dependency of any extension's
  # own package.json; it's meant to be the host CLI. Node's ESM resolver walks
  # every ancestor node_modules directory, so placing a symlink one level up, at
  # ~/.pi/agent/node_modules (outside the npm-managed tree, safe from `pi`'s own
  # installs pruning it), makes it resolvable for every extension underneath.
  # Points at piCodingAgentDist rather than the `pi` package's own store
  # path, since that output no longer ships this tree at all -- see
  # piCodingAgentDist's comment above.
  home.file.".pi/agent/node_modules/@earendil-works/pi-coding-agent".source = piCodingAgentDist;

  # pi's built-in MCP support reads ~/.pi/agent/mcp.json (not the XDG file
  # above). Derived from programs.mcp.servers so there is one server list.
  # The shared entries carry pi-mcp-adapter-only keys: `directTools` becomes
  # pi's `exposure = "hidden"` + per-tool `toolExposure = "direct"`, and
  # `protocolVersion` is dropped.
  home.file.".pi/agent/mcp.json".text = builtins.toJSON {
    mcpServers = lib.mapAttrs (
      _: server:
      let
        direct = server.directTools or [ ];
      in
      lib.filterAttrs (_: v: v != null && v != { }) (
        removeAttrs server [
          "directTools"
          "protocolVersion"
        ]
      )
      // lib.optionalAttrs (direct != [ ]) {
        exposure = "hidden";
        toolExposure = lib.genAttrs direct (_: "direct");
      }
    ) config.programs.mcp.servers;
  };

  home.file.".pi/agent/settings.json".text = builtins.toJSON {
    defaultProvider = "litellm-home";
    defaultModel = "coding";
    quietStartup = true;
    enabledModels = [
      "chat"
      "chat-fast"
      "coding"
      "instruct"
      "instruct-reasoning"
      "orchestrator"
      "planning"
      "research"
    ]
    ++ map (l: "inkling-pi:${l}") inklingPiLevels
    ++ map (l: "qwen4-35b-a3b:${l}") qwen4Levels;
    packages = [
      "npm:@gotgenes/pi-permission-system"
      "npm:@gotgenes/pi-subagents"
      "npm:@juicesharp/rpiv-ask-user-question"
      "npm:@juicesharp/rpiv-todo"
      "npm:pi-bar"
      "npm:pi-context"
      "npm:pi-intercom"
      "npm:pi-lens"
      "npm:pi-simplify"
      "npm:pi-tidy"
      "npm:pi-tool-display"
      "npm:pi-web-access"
    ];
    skills = [
      "~/.claude/skills"
      # The `synced/` tree is Claude Desktop's skill sync bucket, not ours.
      # Its 13 entries describe MCP tool namespaces that don't exist in pi
      # (mcp__computer-use__*, mcp__Claude_Browser__*, Google Workspace
      # connectors), so they only cost context: ~3.1k tokens on every request.
      #
      # Must stay absolute: pi expands `~` in plain resource entries but not
      # in glob patterns, so `!~/...` silently matches nothing.
      "!${config.home.homeDirectory}/.claude/skills/synced/**"
    ];
    compaction = {
      enabled = true;
      reserveTokens = 16384;
      keepRecentTokens = 15000;
    };
    terminal = {
      showTerminalProgress = true;
    };
    theme = "dark";
  };

  home.file.".pi/agent/models.json".text = builtins.toJSON {
    providers = {
      "litellm-home" = {
        baseUrl = "${endpoints.llmApi}/v1";
        api = "openai-completions";
        apiKey = "$LITELLM_KEY";
        compat = {
          supportsDeveloperRole = false;
          supportsReasoningEffort = true;
        };
        models = [
          {
            id = "chat";
            reasoning = true;
            thinkingLevelMap = reasoningThinkingLevelMap;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "chat-fast";
            reasoning = false;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "coding";
            reasoning = true;
            thinkingLevelMap = reasoningThinkingLevelMap;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "instruct";
            reasoning = false;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "instruct-reasoning";
            reasoning = false;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "orchestrator";
            reasoning = true;
            thinkingLevelMap = reasoningThinkingLevelMap;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "planning";
            reasoning = true;
            thinkingLevelMap = reasoningThinkingLevelMap;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
          {
            id = "research";
            reasoning = true;
            thinkingLevelMap = reasoningThinkingLevelMap;
            input = [
              "text"
              "image"
            ];
            contextWindow = 196608;
          }
        ]
        # The effort level is part of the model id, so pi sends no reasoning effort.
        ++ map (l: {
          id = "inkling-pi:${l}";
          reasoning = false;
          input = [
            "text"
            "image"
          ];
          contextWindow = 196608;
        }) inklingPiLevels
        ++ map (l: {
          id = "qwen4-35b-a3b:${l}";
          reasoning = false;
          input = [
            "text"
            "image"
          ];
          contextWindow = 196608;
        }) qwen4Levels;
      };
    };
  };

  programs.claude-code.skills.pi-authoring = "${pi-authoring-skill}";
}
