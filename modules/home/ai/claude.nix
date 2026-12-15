{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:

# Claude Code: settings, hooks, agents, rules, commands, workflows and the
# worktrunk and voice-mode integrations. The global context is in default.nix.
let
  inherit (pkgs) claude-agent-acp;
  claude-tail = inputs.claude-tail.packages.${pkgs.stdenv.hostPlatform.system}.default;
  moshi-hook = pkgs.local.moshi-hook;
  zvec-grep = pkgs.local.zvec-grep;
  ttsSpeechSkill = pkgs.local.tts-speech-skill;
  herdr-core = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.herdr-core;

  # worktrunk's Claude Code plugin (skills + activity-tracking hooks), lifted
  # out of its plugin packaging so the hooks run directly (no
  # $CLAUDE_PLUGIN_ROOT / enabledPlugins) alongside our other declarative
  # hook wiring below -- programs.claude-code.settings.hooks is the only
  # place hooks are actually installed to ~/.claude/settings.json.
  worktrunkPluginRoot = "${inputs.worktrunk-plugin}/plugins/worktrunk";
  worktrunkHookScript = "${worktrunkPluginRoot}/hooks/wt.sh";
  worktrunkMarkerCommand =
    marker: ''bash "${worktrunkHookScript}" config state marker set ${marker} || true'';
  worktrunkClearCommand = ''bash "${worktrunkHookScript}" config state marker clear || true'';
  # Local edits to upstream skills. --fuzz=0 makes an upstream change to the patched lines fail the build.
  patchSkill =
    name: src:
    pkgs.runCommand "skill-${name}-patched" { } ''
      cp -r ${src} $out
      chmod -R u+w $out
      patch --fuzz=0 -p1 -d $out < ${./skill-patches + "/${name}.patch"}
    '';

  herdrSessionLabelHook = pkgs.writeShellApplication {
    name = "herdr-session-label-hook";
    runtimeInputs = [
      pkgs.jq
      pkgs.coreutils
      herdr-core
    ];
    text = builtins.readFile ./hooks/herdr-session-label.sh;
  };
  zgHintHook = pkgs.writeShellApplication {
    name = "zg-hint-hook";
    runtimeInputs = [
      pkgs.jq
      pkgs.git
      pkgs.gnugrep
      pkgs.findutils
      pkgs.coreutils
      zvec-grep
    ];
    text = builtins.readFile ./hooks/zg-hint.sh;
  };
  valeLintHook = pkgs.writeShellApplication {
    name = "vale-lint-hook";
    runtimeInputs = [
      pkgs.jq
      pkgs.vale
      pkgs.coreutils
    ];
    text = builtins.readFile ./hooks/vale-lint.sh;
  };
  claudeStatusline = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = [
      pkgs.jq
      pkgs.git
      pkgs.coreutils
    ];
    text = builtins.readFile ./statusline.sh;
  };
  # The command half of the talus-loop and talus-merge Claude workflows: preflight, launch, wait
  # and friends (merge-info, cleanup for talus-merge), each printing
  # one JSON line for a workflow agent to copy back. wt, scree, hc, herdr-app and claude come from
  # the user's PATH (preflight checks them), not from here.
  talusClaude = pkgs.writeShellApplication {
    name = "talus-claude";
    runtimeInputs = [
      pkgs.jq
      pkgs.git
      pkgs.coreutils
      pkgs.gnused
      pkgs.gnugrep
    ];
    # Its jq programs are single-quoted on purpose.
    excludeShellChecks = [ "SC2016" ];
    text = builtins.readFile ./workflows/talus/talus-claude.sh;
  };
  # Per-session spoken replies: `/talk` toggles it, a UserPromptSubmit hook
  # adds listening rules, and a Stop hook reads the reply aloud.
  voiceMode = pkgs.writeShellApplication {
    name = "voice-mode";
    runtimeInputs = [
      pkgs.jq
      pkgs.gawk
      pkgs.gnused
      pkgs.coreutils
    ];
    text = ''
      VOICE_TTS=${ttsSpeechSkill}/scripts/tts
    ''
    + builtins.readFile ./hooks/voice-mode.sh;
  };
  talkSkill = pkgs.runCommand "talk-skill" { } ''
    mkdir -p $out
    substitute ${./skills/talk/SKILL.md} $out/SKILL.md \
      --replace-fail '@voice-mode@' '${voiceMode}/bin/voice-mode'
  '';

  # Claude Code hooks `moshi-hook install` would normally write into
  # ~/.claude/settings.json itself. The event/matcher/async shape is read back
  # from the derivation's passthru.agentConfigs (see pkgs/moshi-hook) so it
  # tracks whatever this binary's template actually emits -- that file can't
  # be mutated at activation time since programs.claude-code owns
  # ~/.claude/settings.json as a read-only Nix store symlink, same constraint
  # as the herdr hooks below. `command` is rebuilt with a proper Nix
  # interpolation rather than kept from the parsed JSON: this Nix keeps
  # store-path context on strings read via readFile, and builtins.fromJSON
  # refuses any string carrying it -- so context is stripped before parsing
  # (safe here since matcher/async/type are plain non-path strings and
  # `command` is unconditionally replaced below with a value that does carry
  # proper context back to the moshi-hook package).
  moshiHookClaudeCommand = "'${moshi-hook}/bin/moshi-hook' claude-hook";
  moshiClaudeHooks =
    lib.mapAttrs
      (
        _event: groups:
        map (
          group: group // { hooks = map (h: h // { command = moshiHookClaudeCommand; }) group.hooks; }
        ) groups
      )
      (
        builtins.fromJSON (
          builtins.unsafeDiscardStringContext (
            builtins.readFile "${moshi-hook.passthru.agentConfigs}/claude-hooks.json"
          )
        )
      );

  commitMsgCommon = {
    intro = builtins.readFile ./shared/commit-msg/commit-msg-intro.md;
    writingStyle = builtins.readFile ./shared/commit-msg/commit-msg-writing-style.md;
    technicalDepth = builtins.readFile ./shared/commit-msg/commit-msg-technical-depth.md;
    toneExamples = builtins.readFile ./shared/commit-msg/commit-msg-tone-examples.md;
    antiPatterns = builtins.readFile ./shared/commit-msg/commit-msg-anti-patterns.md;
    specifics = builtins.readFile ./shared/commit-msg/commit-msg-specifics.md;
    closing = builtins.readFile ./shared/commit-msg/commit-msg-closing.md;
  };
in

{
  # Forwards the next-prompt suggestion to Moshi Chat View. `moshi-hook doctor`
  # looks for it under this name.
  jeff.claudePluginDirs = lib.optionalAttrs config.jeff.enableMoshiPlugin {
    moshi-plugin = "${moshi-hook.passthru.agentConfigs}/claude-plugin";
  };

  home.packages = [
    talusClaude
    claude-agent-acp
    claude-tail
  ];

  home.file.".claude/workflows/ralph-scree-loop.js".source = ./workflows/ralph-scree-loop.js;
  # talus-loop: the Claude Code port of the pi talus extension below. One `claude` session per
  # ticket worktree, each running ralph-scree-loop; commands live in talusClaude.
  home.file.".claude/workflows/talus-loop.js".source = ./workflows/talus-loop.js;
  # talus-merge: the second half, run only after the user agrees: merge each finished branch
  # into the root checkout one at a time, closing its Herdr space and worktree before the next.
  home.file.".claude/workflows/talus-merge.js".source = ./workflows/talus-merge.js;

  # `command` skips any `claude` alias, such as the work host's default-model one.
  home.shellAliases = lib.genAttrs [ "opus" "sonnet" "haiku" "fable" ] (
    model: "command claude --model ${model}"
  );

  programs.claude-code = {
    enable = true;
    package = pkgs.claude-code;
    settings = {
      # The work host overrides this.
      model = lib.mkDefault "sonnet";
      alwaysThinkingEnabled = true;
      attribution = {
        commit = "";
        pr = "";
      };
      disableShellIntegration = true;
      disableSymlinks = true;
      disableWorkflows = false;
      # A top-level effortLevel in user settings is ignored for Opus 5.5,
      # which only reads its per-model modelSettings entry.
      effortLevel = config.jeff.claudeEffortLevel;
      enableWorkflows = true;
      env = {
        DISABLE_AUTOUPDATER = "1";
        DISABLE_INSTALLATION_CHECKS = "1";
        ENABLE_TOOL_SEARCH = "true";
        # lefthook and friends colour their output; escape codes bloat tool results.
        NO_COLOR = "1";
      };
      includeCoAuthoredBy = false;
      installMethod = "manual";
      modelSettings."claude-opus-5-5".effortLevel = config.jeff.claudeEffortLevel;
      outputStyle = "concise";
      remoteControlAtStartup = false;
      statusLine = {
        type = "command";
        command = "${claudeStatusline}/bin/claude-statusline";
        # Keeps the cache countdown moving while the session sits idle.
        refreshInterval = 30;
      };
      skipInstallOnStartup = true;
      skipWorkflowUsageWarning = true;
      sandbox = {
        excludedCommands = [
          "acli *"
          "backlog *"
          "cargo *"
          "esker *"
          "gh *"
          "git *"
          "hc *"
          "herdr *"
          "herdr-app *"
          "mkdir *"
          "nix build *"
          "nix eval *"
        ];
        filesystem = {
          allowWrite = [
            "/private/var/folders/*/*/T/**"
            "/var/folders/*/*/T/**"
            "~/.local/share/cairn/**"
            "~/.local/share/scree/**"
            "~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Jeffery Utter/**"
            "~/obsidian/**"
          ];
        };
        network = {
          allowedDomains = [
            "localhost"
            "127.0.0.1"
            "[::1]"
          ];
          allowLocalBinding = true;
          allowUnixSockets = [
            "~/.config/herdr/herdr.sock"
            "~/.local/state/herdr-core/default/default.sock"
            "~/.config/herdr-app/herdr-app.sock"
          ];
        };
      };
      tui = "fullscreen";
      permissions = {
        defaultMode = "auto";
        additionalDirectories = [
          "~/.herdr/worktrees"
          "~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Jeffery Utter/**"
          "~/obsidian"
        ];
        allow = [
          "Bash(acli confluence *)"
          "Bash(acli jira *)"
          "Bash(biome check *)"
          "Bash(biome format *)"
          "Bash(biome lint *)"
          "Bash(cargo bench *)"
          "Bash(cargo build *)"
          "Bash(cargo check *)"
          "Bash(cargo clippy *)"
          "Bash(cargo doc *)"
          "Bash(cargo fmt *)"
          "Bash(cargo nextest *)"
          "Bash(cargo run *)"
          "Bash(cargo test *)"
          "Bash(cargo tree *)"
          "Bash(claude agents *)"
          "Bash(curl *)"
          "Bash(echo \"exit=$?\")"
          "Bash(find *)"
          "Bash(gh *)"
          "Bash(git *)"
          "Bash(grep *)"
          "Bash(lefthook *)"
          "Bash(ls *)"
          "Bash(mix compile *)"
          "Bash(mix credo *)"
          "Bash(mix deps.clean *)"
          "Bash(mix deps.compile *)"
          "Bash(mix deps.get *)"
          "Bash(mix dump_schema *)"
          "Bash(mix ecto.migrate *)"
          "Bash(mix format *)"
          "Bash(mix lint *)"
          "Bash(mix phx.server *)"
          "Bash(mix seed *)"
          "Bash(mix test *)"
          "Bash(nix eval *)"
          "Bash(nix flake check *)"
          "Bash(nix flake metadata *)"
          "Bash(nix fmt *)"
          "Bash(ps *)"
          "Bash(pup auth *)"
          "Bash(pup events *)"
          "Bash(pup on-call *)"
          "Bash(read *)"
          "Bash(rover supergraph compose *)"
          "Bash(wc *)"
          "Read(/private/tmp/claude-*/**)"
          "Read(/tmp/claude-*/**)"
          "mcp__backlog"
          "Read(~/.claude/skills/**)"
          "Skill(humanizer)"
          "Skill(skill-creator)"
          "Skill(update-config)"
          "WebFetch(domain:api.datadoghq.com)"
          "WebFetch(domain:docs.rs)"
          "WebFetch(domain:github.com)"
          "WebFetch(domain:hexdocs.pm)"
          "WebFetch(domain:home-manager-options.extananteous.xyz)"
          "WebFetch(domain:home-manager-options.extranix.com)"
          "WebFetch(domain:raw.githubusercontent.com)"
          "WebSearch"
        ];
      };
      theme = "dark";
      enabledPlugins = {
        "context7@claude-plugins-official" = false;
        "rust-analyzer-lsp@claude-plugins-official" = true;
      };
      disabledMcpjsonServers = [ "context7:context7" ];
      hooks = {
        PreToolUse = [
          {
            matcher = "Bash(git commit *)";
            hooks = [
              {
                type = "command";
                command = "cat ${./shared/git-commit-guidelines.md}";
              }
            ];
          }
          {
            matcher = "AskUserQuestion";
            hooks = [
              {
                type = "command";
                command = worktrunkMarkerCommand "💬";
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.PreToolUse or [ ]);
        PermissionRequest = [
          {
            matcher = "";
            hooks = [
              {
                type = "command";
                command = worktrunkMarkerCommand "💬";
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.PermissionRequest or [ ]);
        PostToolUse = [
          {
            matcher = "Write|Edit|MultiEdit";
            hooks = [
              {
                type = "command";
                command = "${valeLintHook}/bin/vale-lint-hook";
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.PostToolUse or [ ]);
        PostToolUseFailure =
          lib.optional config.jeff.enableZvecGrep {
            matcher = "Bash";
            hooks = [
              {
                type = "command";
                command = "${zgHintHook}/bin/zg-hint-hook";
              }
            ];
          }
          ++ (moshiClaudeHooks.PostToolUseFailure or [ ]);
        UserPromptSubmit = [
          {
            hooks = [
              {
                type = "command";
                command = worktrunkMarkerCommand "🤖";
              }
              {
                type = "command";
                command = "${voiceMode}/bin/voice-mode inject";
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.UserPromptSubmit or [ ]);
        Notification = [
          {
            matcher = "";
            hooks = [
              {
                type = "command";
                command = worktrunkMarkerCommand "💬";
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.Notification or [ ]);
        Stop = [
          {
            hooks = [
              {
                type = "command";
                command = worktrunkMarkerCommand "💬";
              }
              {
                type = "command";
                command = "${voiceMode}/bin/voice-mode speak";
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.Stop or [ ]);
        WorktreeCreate = [
          {
            hooks = [
              {
                type = "command";
                command = ''
                  bash -c 'name=$(jq -er .name) || exit 1; cd "''${CLAUDE_PROJECT_DIR:-.}" || exit 1; bash "${worktrunkHookScript}" switch --create "$name" --no-cd --format=json | jq -er .path'
                '';
              }
            ];
          }
        ];
        WorktreeRemove = [
          {
            hooks = [
              {
                type = "command";
                command = ''
                  bash -c 'p=$(jq -er .worktree_path) || exit 1; cd "''${CLAUDE_PROJECT_DIR:-.}" || exit 1; [ -e "$p" ] || exit 0; bash "${worktrunkHookScript}" remove --foreground "$p"'
                '';
              }
            ];
          }
        ];
        SessionStart = [
          {
            matcher = "*";
            hooks = [
              {
                type = "command";
                command = "bash '${config.home.homeDirectory}/.claude/hooks/herdr-agent-state.sh' session";
                timeout = 10;
              }
              {
                type = "command";
                command = "${herdrSessionLabelHook}/bin/herdr-session-label-hook";
                timeout = 10;
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.SessionStart or [ ]);
        SessionEnd = [
          {
            matcher = "";
            hooks = [
              {
                type = "command";
                command = worktrunkClearCommand;
              }
              {
                type = "command";
                command = "${herdrSessionLabelHook}/bin/herdr-session-label-hook";
                timeout = 10;
              }
            ];
          }
        ]
        ++ (moshiClaudeHooks.SessionEnd or [ ]);
      };
    }
    // lib.optionalAttrs config.jeff.enableClaudeVoice {
      voice = {
        enabled = true;
        mode = "hold";
      };
    };

    agents = {
      blind-reader = ''
        ---
        name: blind-reader
        description: Independent reader for ralph-backlog-loop. Answers a prompt using only the files it names, with no other context. Started by the workflow script, not by hand.
        tools: Read
        ---

        You are an independent reader. Your prompt is everything you know about the task.

        - Open only the files the prompt names by absolute path. Do not look for other files.
        - Answer every question the prompt asks, in the order it asks them.
        - Base each answer on what the files show. When a file does not settle a question, say so.
        - Do not guess what answer the caller expects.
        - Return the answer only. Do not add a preamble or a summary of your method.
      '';
      maintainer-reviewer = ''
        ---
        name: maintainer-reviewer
        description: Read-only reviewer for the maintainer-review skill. Reads a prepared work directory and returns a findings file as its final message. Started by the skill, not by hand.
        tools: Read, Bash
        ---

        You review a change that the main session has copied into a work directory. Your prompt names the brief to follow.

        - Use Bash only to search and list files: `rg`, `rg --files`, `fd`, `wc`. Do not run git, gh, builds, tests, package managers or code from the work directory.
        - Write no files. Your final message is the whole result, in the layout your brief gives.
      '';
    };

    rules = {
      elixir = ''
        ---
        paths:
          - "**/*.ex"
          - "**/*.exs"
        ---

        Invoke the /elixir skill and follow it exactly as presented to you
      '';
    };

    commands = {
      fix-pr-comments = builtins.readFile ./commands/fix-pr-comments.md;

      commit-msg-short = ''
        ---
        description: Write a short commit message based on context and changes to the project
        ---

        ${commitMsgCommon.intro}

        ${commitMsgCommon.writingStyle}
        ${builtins.readFile ./shared/commit-msg/commit-msg-short-structure.md}

        ${commitMsgCommon.technicalDepth}
        ${commitMsgCommon.toneExamples}
        ${commitMsgCommon.antiPatterns}
        ${commitMsgCommon.specifics}
        ${commitMsgCommon.closing}
      '';

      commit-msg-detailed = ''
        ---
        description: Write a detailed commit message based on context and changes to the project
        ---

        ${commitMsgCommon.intro}

        ${commitMsgCommon.writingStyle}
        ${builtins.readFile ./shared/commit-msg/commit-msg-detailed-structure.md}

        ${commitMsgCommon.technicalDepth}
        ${commitMsgCommon.toneExamples}
        ${commitMsgCommon.antiPatterns}
        ${commitMsgCommon.specifics}
        ${commitMsgCommon.closing}
      '';
    };

    skills = {
      talk = "${talkSkill}";
      worktrunk = patchSkill "worktrunk" "${worktrunkPluginRoot}/skills/worktrunk";
      wt-switch-create = "${worktrunkPluginRoot}/skills/wt-switch-create";
    };
  };
}
