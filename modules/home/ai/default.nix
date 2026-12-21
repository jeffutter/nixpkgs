{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:

# AI agent tooling shared by every harness: the jeff.* options, the global agent
# context, endpoints, MCP servers and moshi-hook. Each harness and area has its
# own file: claude.nix, pi.nix, herdr.nix and skills.nix.
let
  moshi-hook = pkgs.local.moshi-hook;
  zvec-grep = pkgs.local.zvec-grep;
  even-terminal = pkgs.local.even-terminal;
  # Only the HTTP client (notectl-remote) is installed, exposed as `notectl` and pointed at the
  # homelab server. NOTECTL_SERVER can still be overridden in the environment or with --server.
  notectl = pkgs.runCommand "notectl" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
    makeWrapper ${
      inputs.notectl.packages.${pkgs.stdenv.hostPlatform.system}.notectl-remote
    }/bin/notectl-remote $out/bin/notectl \
      --set-default NOTECTL_SERVER http://notectl.home.jeffutter.com:5680
  '';
  # Network endpoints, one per model use (see options.jeff.endpoints). Skill
  # sources hold no addresses: scripts and SKILL.md prose read the environment
  # variables below. fish's shellInit exports them on every shell start, not
  # through home.sessionVariables, whose once-per-login guard
  # (__HM_SESS_VARS_SOURCED) hides a rebuilt value from every shell started
  # under the old session. Every agent started from a shell gets them.
  endpoints = config.jeff.endpoints;
  endpointEnv = {
    TTS_API = endpoints.ttsApi;
    STT_API = endpoints.sttApi;
    IMAGE_API = endpoints.imageApi;
    MUSIC_API = endpoints.musicApi;
    TALKING_HEAD_API = endpoints.talkingHeadApi;
    TALKING_HEAD_SSH = endpoints.talkingHeadSsh;
    LORA_SSH = endpoints.loraSsh;
    LORA_UI = endpoints.loraUi;
  };

  # The global context file every agent harness gets, assembled per harness:
  # a shared core (design bias, working preferences) behind an environment
  # preamble naming that harness's own nix-managed paths. Claude Code reads it
  # as ~/.claude/CLAUDE.md, pi as ~/.pi/agent/AGENTS.md.
  mkAgentContext =
    preamble:
    preamble
    + "\n"
    + builtins.readFile ./context/core.md
    + lib.optionalString pkgs.stdenv.hostPlatform.isDarwin (builtins.readFile ./context/macos.md)
    + lib.optionalString config.jeff.enableZvecGrep ("\n" + builtins.readFile ./context/code-search.md);
in

{
  imports = [
    ./claude-plugin-dirs.nix
    ./claude.nix
    ./herdr.nix
    ./pi.nix
    ./review-spawner.nix
    ./skills.nix
  ];

  # kami reads its brand profile from ~/.config/kami/brand.md at runtime
  # (XDG, not baked into the skill package) -- see the xdg.configFile
  # deployment below.
  options.jeff.kamiSkillBrand = lib.mkOption {
    type = lib.types.path;
    default = ./kami/brand.md;
  };

  # Claude Code voice mode. Enabled only on hosts with physical access (local
  # laptops/desktops); left off on remote/headless machines where audio is
  # unwanted.
  options.jeff.enableClaudeVoice = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  # moshi-hook's Claude Code plugin. Off where managed policy rules plugins
  # out; the moshi hooks and skill are installed either way.
  options.jeff.enableMoshiPlugin = lib.mkOption {
    type = lib.types.bool;
    default = true;
  };

  # Apollo's server/federation skills are only relevant to Jeff's work
  # projects; keep them off other hosts to avoid clutter.
  options.jeff.enableApolloSkills = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  # zvec-grep (hybrid ripgrep + semantic workspace search, `zg`). Installs the
  # CLI, registers its MCP server, and (via darwin.nix/linux.nix) runs its
  # daemon as a login service. Only enabled on hosts that opt in, since the
  # daemon and its embedding models are unwanted dead weight elsewhere.
  options.jeff.enableZvecGrep = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  # Network endpoints, one per model use, not per machine: skills say "the TTS
  # API" and never name a host, so moving a service means editing one value here.
  # Two uses that run different models never share an entry, even when they
  # point at the same URL today, so repointing one cannot move the other. The skill
  # ones are exported as env vars (endpointEnv); llmApi and deciderApi feed the pi
  # config directly. No trailing slash. A skill appends its own API path to the
  # bare ones.
  options.jeff.endpoints =
    let
      # Where each service lives today. Roles below pick one as their default.
      litellm = "https://litellm.home.jeffutter.com";
      homelabSwap = "https://llama.home.jeffutter.com";
      sparkSwap = "http://gx10.home.jeffutter.com:8000";
      sparkSsh = "jeffutter@gx10.home.jeffutter.com";
      sparkTrainerUi = "http://gx10.home.jeffutter.com:8081";
      endpoint =
        default: description:
        lib.mkOption {
          type = lib.types.str;
          inherit default description;
        };
    in
    lib.mkOption {
      default = { };
      type = lib.types.submodule {
        options = {
          llmApi = endpoint litellm "Chat models for pi (provider litellm-home). Bare base URL; Nix adds /v1.";
          deciderApi = endpoint litellm "Decider classifier model for thinking-router. Bare base URL; Nix adds /v1.";
          ttsApi = endpoint homelabSwap "Text-to-speech: tts-speech, voice mode, narrated-video, narrated-presentation. Bare base URL; each tool adds /v1.";
          sttApi = endpoint homelabSwap "Speech-to-text: stt-transcribe, the narration check, yue2 lyric check, song-cover lyrics and word timing. Bare base URL; each tool adds its own path (/v1/..., /upstream/...).";
          imageApi = endpoint sparkSwap "ComfyUI image models, bare base URL (comfy adds /upstream/comfyui).";
          musicApi = endpoint sparkSwap "Music on the GPU host's audio.cpp: YuE2 generation (yue2 adds /audioapi) and song-cover's SheetSage2 (cover adds /upstream/audiocpp). Bare base URL.";
          talkingHeadApi = endpoint sparkSwap "SoulX-FlashHead video models, bare base URL (flashhead adds /audioapi).";
          talkingHeadSsh = endpoint sparkSsh "ssh target flashhead stages inputs to and reads logs from.";
          loraSsh = endpoint sparkSsh "ssh target of the LoRA trainer (character-lora-training skill).";
          loraUi = endpoint sparkTrainerUi "Web UI of the LoRA trainer.";
        };
      };
    };

  # Host-specific Claude Code context, appended to the environment preamble in
  # ~/.claude/CLAUDE.md. The work machine uses it for how its managed sandbox
  # treats git/gh/acli, which doesn't apply anywhere else.
  options.jeff.claudeContextExtra = lib.mkOption {
    type = lib.types.lines;
    default = "";
  };

  # Claude Code's default effort level. Set here rather than via /effort,
  # which can't write to the read-only settings.json symlink.
  options.jeff.claudeEffortLevel = lib.mkOption {
    type = lib.types.enum [
      "low"
      "medium"
      "high"
      "xhigh"
      "max"
    ];
    default = "medium";
  };

  config = {
    home.packages =
      with pkgs;
      [
        even-terminal
        notectl
        moshi-hook
        (llm.withPlugins {
          llm-cmd = true;
          llm-jq = true;
        })
      ]
      ++ lib.optional config.jeff.enableZvecGrep zvec-grep;

    # Model for every new zg index. The daemon (darwin.nix / linux.nix) reads
    # the same value. jina-v2-base-code is code-trained; zg's default
    # potion-code-16m-v2 is a static model2vec embedding that ranked the right
    # function first for 1 of 10 concept queries on blueprint, jina for 8.
    # An existing index keeps the model it was built with.
    home.sessionVariables = lib.optionalAttrs config.jeff.enableZvecGrep {
      ZVEC_GREP_EMBEDDING = "local/jina-embeddings-v2-base-code";
    };

    programs.fish.shellInit = lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: value: "set -gx ${name} ${lib.escapeShellArg value}") (
        endpointEnv
        // {
          # visual-plan and visual-recap: no uploads to the hosted Plan service.
          AGENT_NATIVE_PLANS_MODE = "local-files";
        }
      )
    );

    xdg.configFile = {
      "kami/brand.md".source = config.jeff.kamiSkillBrand;

      "maintainer-review/reviewer.md".source = ./maintainer-review/reviewer.md;
    };

    # Nix pins moshi-hook, so its self-updater can only fail against the
    # read-only store. `set` edits one key of ~/.config/moshi/config.toml and
    # leaves the rest, which the file stays writable for. Runs before the
    # daemon restarts so the new process reads it.
    home.activation.moshiHookAutoUpdate =
      lib.hm.dag.entryBetween [ "reloadSystemd" "setupLaunchAgents" ] [ "writeBoundary" ]
        ''
          run ${moshi-hook}/bin/moshi-hook set auto-update off
        '';

    # Tool-agnostic global MCP config, read by pi-mcp-adapter (and any other
    # MCP-aware tool that follows the same convention) from
    # $XDG_CONFIG_HOME/mcp/mcp.json. Previously hand-maintained as a loose
    # file at ~/.config/mcp/mcp.json; declared here instead so it's tracked
    # alongside the rest of the AI tooling config.
    programs.mcp = {
      enable = true;
      servers = {
        context7 = {
          url = "https://mcp.context7.com/mcp";
          protocolVersion = "auto";
        };
      }
      // lib.optionalAttrs config.jeff.enableZvecGrep {
        # Talks to the daemon started by launchd.agents.zvec-grep /
        # systemd.user.services.zvec-grep (darwin.nix / linux.nix), not
        # spawned by the MCP client itself -- the service must be running.
        zvec-grep = {
          url = "http://127.0.0.1:7999/mcp";
        };
      };
    };

    home.file.".pi/agent/AGENTS.md".text = mkAgentContext (builtins.readFile ./context/env-pi.md);

    programs.claude-code.context = mkAgentContext (
      builtins.readFile ./context/env-claude.md
      + lib.optionalString (config.jeff.claudeContextExtra != "") ("\n" + config.jeff.claudeContextExtra)
    );

    programs.claude-code.skills = {
      moshi-visuals = "${moshi-hook.passthru.agentConfigs}/claude-skill";
    }
    // lib.optionalAttrs config.jeff.enableZvecGrep {
      zg = ./skills/zg;
    };
  };
}
