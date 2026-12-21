{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  my_google-cloud-sdk = pkgs.google-cloud-sdk.withExtraComponents [
    pkgs.google-cloud-sdk.components.gke-gcloud-auth-plugin
  ];
  inherit (pkgs) thaw;
  graphql-document-utils =
    inputs.graphql-document-utils.packages.${pkgs.stdenv.hostPlatform.system}.default;
  meethook = inputs.meethook.packages.${pkgs.stdenv.hostPlatform.system}.meethook-app;
  pup = pkgs.local.datadog-pup;
  ldcli = pkgs.local.ldcli;
  jira-axi = pkgs.local.jira-axi;
  confluence-axi = pkgs.local.confluence-axi;
  agent-slack = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.agent-slack;
  iosSimSkills = {
    ios-sim-drive = ./skills/ios-sim-drive;
    ios-sim-record = ./skills/ios-sim-record;
    ios-sim-compare = ./skills/ios-sim-compare;
  };
  # Shared by every wrapper that runs simlib scripts outside the sandbox.
  iosSimEnv = ''
    export PYTHONPATH=${
      lib.concatMapStringsSep ":" (skill: "${skill}/scripts") (lib.attrValues iosSimSkills)
    }
    export PATH=${
      lib.makeBinPath [
        pkgs.ffmpeg
        pkgs.tesseract
      ]
    }:$PATH
  '';

  # pup captures its embedded Datadog skills (skills/<name>/SKILL.md) and domain
  # subagents (agents/<name>.md) into pup.skills at build time. Wiring the whole
  # bundle costs ~2.4k resident context tokens per session (~60 skill/agent
  # listing entries), so allowlist the ones actually in use instead. To wire
  # everything again, drop the filter and restore the agents listToAttrs below.
  # Skills are symlinked by store path (the claude-code module treats path-like
  # strings as skill directories); agents are inlined as text since that option
  # only symlinks true Nix paths, not store-path strings.
  pupSkillsKeep = [ "dd-pup" ];
  pupSkills = builtins.listToAttrs (
    map
      (name: {
        inherit name;
        value =
          if name == "dd-pup" then
            pkgs.runCommand "dd-pup-work" { } ''
              cp -r ${pup.skills}/skills/dd-pup $out
              chmod -R u+w $out
              cat ${./pup-dlp.md} >> $out/SKILL.md
            ''
          else
            "${pup.skills}/skills/${name}";
      })
      (
        builtins.filter (name: builtins.elem name pupSkillsKeep) (
          builtins.attrNames (builtins.readDir "${pup.skills}/skills")
        )
      )
  );
  pupAgents = { };
in
{
  imports = [
    ../../modules/home/languages/elixir.nix
    ../../modules/home/languages/rust.nix
    ../../modules/home/languages/go.nix
    ../../modules/home/languages/python.nix
    ../../modules/home/languages/javascript.nix
    ../../modules/home/languages/java.nix
    ../../modules/home/ai
  ];

  home.packages = with pkgs; [
    acli
    # argocd
    colima
    confluence-axi
    graphql-document-utils
    grpcurl
    jira-axi
    ldcli
    llvmPackages.bintools
    meethook
    my_google-cloud-sdk
    pup
    thaw
    agent-slack
  ];

  home.file.".ssh/allowed_signers".text = ''
    jeffery.utter@pennentertainment.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPoH8Rk7wSl/PdXDU0s/8F/e0z0/Brl1OdDDuJB7iLYO
  '';

  programs.git =
    let
      mkWorkConfig = dir: {
        condition = "gitdir:${dir}";
        contents = {
          user.email = "jeffery.utter@pennentertainment.com";
          user.signingKey = "~/.ssh/id_ed25519-penn-interactive";
          gpg.format = "ssh";
          gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
          commit.gpgSign = true;
          tag.gpgSign = true;
        };
      };
    in
    {
      includes = [
        (mkWorkConfig "~/theScore/**")
        (mkWorkConfig "~/.claude/plugins/marketplaces/penn-interactive-claude-code")
      ];
      ignores = [
        ".classpath"
        ".factorypath"
        ".project"
        ".settings"
      ];
      settings = {
        url."git@github.com-penn-interactive:penn-interactive/" = {
          insteadOf = "git@github.com:penn-interactive/";
        };
        url."ssh://git@github.com-penn-interactive/penn-interactive/" = {
          insteadOf = "ssh://git@github.com/penn-interactive/";
        };
        url."git@github.com-penn-interactive:Jeffery-Utter_pennent/" = {
          insteadOf = "git@github.com:Jeffery-Utter_pennent/";
        };
        url."ssh://git@github.com-penn-interactive/Jeffery-Utter_pennent/" = {
          insteadOf = "ssh://git@github.com/Jeffery-Utter_pennent/";
        };
      };
    };

  programs.ssh = {
    settings = {
      "github.com-penn-interactive" = {
        HostName = "github.com";
        User = "git";
        AddKeysToAgent = "yes";
        IdentitiesOnly = true;
        IdentityFile = "~/.ssh/id_ed25519-penn-interactive";
      };
    };
  };

  programs.keychain.keys = [ "id_ed25519" ];

  programs.claude-code.settings.model = "opus";

  # agent-browser's Chrome exits 21 under this sandbox, and td is not on PATH here.
  programs.claude-code.settings.skillOverrides = {
    agent-browser = "off";
    todoist-cli = "off";
  };

  programs.claude-code.skills = {
    # Each npm tarball ships its own SKILL.md, versioned with the binary.
    confluence-axi = "${confluence-axi}/lib/node_modules/confluence-axi/skills/confluence-axi";
    jira-axi = "${jira-axi}/lib/node_modules/jira-axi/skills/jira-axi";
    dlp-session-repair = ./skills/dlp-session-repair;
    # Generic, but it drives graphql-document-utils, which only this host installs.
    graphql-query-plan-analysis = ../../modules/home/ai/skills/graphql-query-plan-analysis;
  }
  // iosSimSkills
  // pupSkills;

  programs.claude-code.agents = pupAgents;

  # jira-axi shells out to acli; confluence-axi and agent-slack keep their tokens
  # in the keychain. None of them work sandboxed. AXe drives the iOS simulator
  # over CoreSimulator, which the sandbox blocks; simdrive (the ios-sim-drive
  # skill) and sportsbook-sim (pi-ctl's simulator scripts) wrap axe, so they
  # need the same exclusion. xcodebuild and SwiftPM nest their own sandbox-exec,
  # fetch private packages over SSH and talk to CoreSimulator. videowright render
  # launches headless Chromium, which dies sandboxed (mach port rendezvous denied),
  # and videowright dev's Vite watcher misses file changes when sandboxed.
  programs.claude-code.settings.sandbox.excludedCommands = [
    "agent-slack *"
    "axe *"
    "confluence-axi *"
    "jira-axi *"
    "simdrive *"
    "sportsbook-sim *"
    "swift build *"
    "swift package *"
    "swift test *"
    "videowright *"
    "xcodebuild *"
  ];

  programs.claude-code.settings.permissions.allow = [
    "Bash(agent-slack *)"
    "Bash(axe *)"
    "Bash(confluence-axi *)"
    "Bash(jira-axi *)"
    "Bash(simdrive *)"
    "Bash(sportsbook-sim *)"
    "Bash(swift build *)"
    "Bash(swift package *)"
    "Bash(swift test *)"
    "Bash(xcodebuild *)"
  ];

  home.file."bin/simdrive" = {
    executable = true;
    text = ''
      #!/bin/sh
      ${iosSimEnv}
      exec ${pkgs.python3}/bin/python3 ${iosSimSkills.ios-sim-drive}/scripts/simdrive.py "$@"
    '';
  };

  # Runs pi-ctl's working copy, so edits to its scripts need no rebuild.
  home.file."bin/sportsbook-sim" = {
    executable = true;
    text = ''
      #!/bin/sh
      ${iosSimEnv}
      exec ${pkgs.python3}/bin/python3 "$HOME/claude/pi-ctl/bin/sportsbook-sim.py" "$@"
    '';
  };

  programs.claude-code.settings.sandbox.filesystem.allowWrite = [
    "~/theScore/*/.git/**"
  ];

  programs.claude-code.settings.sandbox.network.allowedDomains = [
    "slack.com"
    "*.slack.com"
    "*.slack-edge.com"
  ];

  jeff.kamiSkillBrand = ./kami/brand.md;

  jeff.enableClaudeVoice = true;

  jeff.enableApolloSkills = true;

  jeff.enableMoshiPlugin = false;

  jeff.enableZvecGrep = true;

  jeff.claudeEffortLevel = "high";

  # The excluded-command list in the context is generated from the same nix
  # setting that feeds settings.json, so the two cannot drift. Managed-policy
  # exclusions are named by hand in the markdown.
  jeff.claudeContextExtra =
    let
      excluded = map (c: "`" + lib.removeSuffix " *" c + "`") (
        lib.naturalSort config.programs.claude-code.settings.sandbox.excludedCommands
      );
    in
    builtins.replaceStrings [ "@EXCLUDED@" ] [ (lib.concatStringsSep ", " excluded) ] (
      builtins.readFile ./claude-context.md
    );

  # Managed settings pin Sonnet; the CLI flag overrides the pin.
  programs.fish.shellAliases.claude = "command claude --model opus";
}
