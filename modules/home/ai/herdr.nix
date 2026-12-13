{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:

# herdr, herdr-core, herdr-app and herdr-automations: packages, config, the
# herdr-app mods and keymap, the scheduler service, and the agent integrations.
let
  cairn-herdr-mod = inputs.cairn.packages.${pkgs.stdenv.hostPlatform.system}.herdr-mod;
  scree-herdr-mod = inputs.scree.packages.${pkgs.stdenv.hostPlatform.system}.herdr-mod;
  herdr = inputs.herdr.packages.${pkgs.stdenv.hostPlatform.system}.default;
  herdr-core = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.herdr-core;
  herdr-app = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.herdr-app;
  # herdr-automations runs as the login service below instead of `herdr-automations service
  # install`, so the panel's Start button restarts that service rather than writing a second one.
  herdrAutomationsLaunchdLabel = "org.nix-community.home.herdr-automations";
  herdr-automations = pkgs.local.herdr-automations.override {
    serviceStart =
      if pkgs.stdenv.hostPlatform.isDarwin then
        [
          "/bin/sh"
          "-c"
          ''/bin/launchctl kickstart "gui/$(/usr/bin/id -u)/${herdrAutomationsLaunchdLabel}"''
        ]
      else
        [
          "${pkgs.systemd}/bin/systemctl"
          "--user"
          "restart"
          "herdr-automations.service"
        ];
  };
  # The paths `herdr plugin config-dir dnzzl.automations` and the CLI's own fallback resolve to,
  # so the service, a shell and the herdr-app panel all read the same automations.yaml.
  herdrAutomationsConfigDir = "${config.home.homeDirectory}/.config/herdr/plugins/config/dnzzl.automations";
  herdrAutomationsStateDir = "${config.home.homeDirectory}/.local/state/herdr/plugins/dnzzl.automations";
  # A login service starts with a bare PATH; runs need hc, git and the agents (claude, pi, ...).
  herdrAutomationsPath = lib.concatStringsSep ":" (
    [
      "${config.home.homeDirectory}/.local/bin"
      "${config.home.profileDirectory}/bin"
      "/etc/profiles/per-user/${config.home.username}/bin"
      "/run/current-system/sw/bin"
      "/nix/var/nix/profiles/default/bin"
    ]
    ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin "/opt/homebrew/bin"
    ++ [
      "/usr/local/bin"
      "/usr/bin"
      "/bin"
      "/usr/sbin"
      "/sbin"
    ]
  );
  herdrAutomationsEnv = {
    PATH = herdrAutomationsPath;
    HERDR_PLUGIN_CONFIG_DIR = herdrAutomationsConfigDir;
    HERDR_PLUGIN_STATE_DIR = herdrAutomationsStateDir;
  };
  herdrConfig = {
    onboarding = false;
    theme = {
      name = "tokyo-night";
      auto_switch = false;
    };
    ui = {
      agent_panel_sort = "priority";
      show_agent_labels_on_pane_borders = true;
      toast.delivery = "herdr";
    };
    keys = {
      prefix = "ctrl+a";
      # open_worktree = "prefix+shift+o";
      # remove_worktree = "prefix+alt+d";
      focus_agent = "prefix+shift+1..9";
      previous_agent = "prefix+<";
      next_agent = "prefix+>";
      next_workspace = "prefix+]";
      previous_workspace = "prefix+[";
      focus_pane_left = "prefix+left";
      focus_pane_down = "prefix+down";
      focus_pane_up = "prefix+up";
      focus_pane_right = "prefix+right";
      command = [
        {
          # open in a split beside your work
          key = "prefix+f";
          type = "shell";
          command = "herdr plugin action invoke open-file-viewer --plugin herdr-file-viewer";
          description = "File Vewer: Open";
        }
        {
          # ...or in its own tab
          key = "prefix+shift+f";
          type = "shell";
          command = "herdr plugin action invoke open-file-viewer-tab --plugin herdr-file-viewer";
          description = "File Vewer: Open Tab";
        }
        {
          # temporary pane; closes when hunk exits
          key = "cmd+r";
          type = "pane";
          command = "hunk diff";
          description = "Hunk: review working tree changes";
        }
        {
          # override herdr's built-in "new worktree" key with worktrunk's
          # default-branch switch/create picker
          key = "prefix+shift+g";
          type = "plugin_action";
          command = "worktrunk.open";
          description = "Worktree: switch / create from default branch";
        }
        {
          key = "prefix+shift+o";
          type = "plugin_action";
          command = "worktrunk.open";
          description = "Worktree: open existing or create from default branch";
        }
        {
          key = "prefix+shift+c";
          type = "plugin_action";
          command = "worktrunk.open-current";
          description = "Worktree: switch / create from current branch";
        }
        {
          key = "prefix+shift+e";
          type = "plugin_action";
          command = "worktrunk.remove";
          description = "Worktree: remove";
        }
      ];
    };
  };

  # herdr-app (the desktop app) reads ~/.config/herdr-app, not herdr's config.toml.
  # An action is { command, args }, { overlay } (opened with the space and folder), or { keys }.
  herdrAppCommand = command: args: { inherit command args; };
  # Sizes match the shipped new-menu and menu mods' worktree dialogs.
  herdrAppWorktree = action: width: height: {
    overlay = {
      mod = "my-worktree";
      kind = "dialog";
      inherit width height;
      props = { inherit action; };
    };
  };
  # Keys outside the prefix whose command needs more than one argument open a one-shot action mod.
  herdrAppActions = {
    key-hunk = herdrAppCommand "pane.split" {
      direction = "right";
      argv = [
        "hunk"
        "diff"
      ];
    };
  };
  # What ctrl-a then <key> does, keyed by the typed character or, for keys that type none, the
  # keystroke. Old herdr's built-in prefix defaults with a herdr-app command, then config.toml binds.
  # `section` and `label` feed the ctrl-a ? panel in list order; one row per `group` or label.
  herdrAppPrefixList =
    let
      c = herdrAppCommand;
      bind =
        section: key: label: action:
        action // { inherit section key label; };
      tab = bind "Tabs";
      space = bind "Spaces";
      pane = bind "Panes";
      agent = bind "Agents";
      work = bind "Files and worktrees";
      app = bind "App";
      # Navigation entries keep the prefix popup open for a repeat window.
      rep = action: action // { repeat = true; };
      go = key: direction: pane key "Focus pane ${direction}" (rep (c "pane.go" { inherit direction; }));
    in
    [
      (tab "c" "New tab" (c "tab.new" { }))
      (tab "n" "Next tab" (rep (c "tab.next" { })))
      (tab "p" "Previous tab" (rep (c "tab.prev" { })))
    ]
    ++ map (
      n: tab (toString n) "Select tab by number" (c "tab.select" { index = n; }) // { group = "1-9"; }
    ) (lib.range 1 9)
    ++ [
      (tab "T" "Rename tab" (c "tab.rename" { }))
      (tab "X" "Close tab" (c "tab.close" { }))
      (space "N" "New space" (c "space.new" { }))
      (space "]" "Next space" (rep (c "space.next" { })))
      (space "[" "Previous space" (rep (c "space.prev" { })))
      (space "w" "Pick a space or tab" (c "mod.open" { name = "picker"; }))
      (space "W" "Rename space" (c "space.rename" { }))
      (space "D" "Close space" (c "space.close" { }))
      (go "h" "left")
      (go "left" "left")
      (go "j" "down")
      (go "down" "down")
      (go "k" "up")
      (go "up" "up")
      (go "l" "right")
      (go "right" "right")
      (pane "v" "Split right" (c "pane.split" { direction = "right"; }))
      (pane "-" "Split down" (c "pane.split" { direction = "down"; }))
      (pane "z" "Zoom pane" (c "pane.zoom" { }))
      (pane "x" "Close pane" (c "pane.close" { }))
      (agent ">" "Next agent" (rep (c "agent.next" { })))
      (agent "<" "Previous agent" (rep (c "agent.prev" { })))
      (work "f" "Files beside this pane" (
        c "pane.split" {
          direction = "right";
          mod = "files";
        }
      ))
      (work "F" "Files in a new tab" (
        c "tab.new" {
          name = "files";
          mod = "files";
        }
      ))
      (work "G" "Open worktree" (herdrAppWorktree "open" 560 480))
      (work "O" "Open worktree" (herdrAppWorktree "open" 560 480))
      (work "C" "New worktree from this branch" (herdrAppWorktree "new" 460 280))
      (work "E" "Remove worktree" (herdrAppWorktree "remove" 440 260))
      (app "b" "Toggle sidebar" (c "layout.toggle" { id = "sidebar"; }))
      (app "s" "Settings" (c "app.settings" { }))
      (app "?" "These keys" (c "mod.open" { name = "prefix-help"; }))
      (app "ctrl-a" "Send ctrl-a to the terminal" { keys = "ctrl+a"; })
    ];
  herdrAppPrefixMod =
    source:
    pkgs.replaceVars source {
      prefixLib = builtins.replaceStrings [ "@bindings@" ] [ (builtins.toJSON herdrAppPrefixList) ] (
        builtins.readFile ./herdr-app/prefix-lib.js
      );
    };
  herdrAppModFiles =
    lib.concatMapAttrs (name: action: {
      "herdr-app/mods/${name}/main.js".source = pkgs.replaceVars ./herdr-app/action.js {
        action = builtins.toJSON action;
      };
      "herdr-app/mods/${name}/mod.json".text = builtins.toJSON {
        place = "none";
        overlay = {
          kind = "popup";
          width = 1;
          height = 1;
          frame = "none";
        };
      };
    }) herdrAppActions
    // {
      "herdr-app/mods/attention-sound/main.js".source = ./herdr-app/attention-sound.js;
      "herdr-app/mods/attention-sound/mod.json".text = builtins.toJSON { place = "none"; };
      "herdr-app/mods/prefix/main.js".source = herdrAppPrefixMod ./herdr-app/prefix.js;
      "herdr-app/mods/prefix/mod.json".text = builtins.toJSON {
        place = "none";
        overlay = {
          kind = "popup";
          at = "top";
          offset = 40;
          width = 340;
          height = 40;
        };
      };
      "herdr-app/mods/prefix-help/main.js".source = herdrAppPrefixMod ./herdr-app/prefix-help.js;
      "herdr-app/mods/prefix-help/mod.json".text = builtins.toJSON {
        place = "none";
        overlay = {
          kind = "dialog";
          width = 720;
          height = 560;
        };
      };
    };
  herdrAppPrefixKeys = {
    "cmd-r" = "mod.open:key-hunk";
  };
  # herdr-app's shipped mods exist only inside its binary, which writes them to its home on
  # start. Run it once against a scratch home, copy each mod this config changes to my-<name>,
  # and apply ai/herdr-app/patches/<name>.patch with no fuzz: a herdr-app update that moves
  # the patched lines fails this build instead of leaving a stale clone.
  # Logic lives in whole files under ai/herdr-app/mod-files/<name>/, appended to the patched
  # main.js (herdr-app rejects a sibling import that is a symlink into the store), so a patch is
  # only a few call sites. my-worktree runs worktrunk instead of git (worktrunk.js); my-agents
  # draws each agent's space avatar (space-mark.js); my-menu, my-new-menu, my-spaces and my-tabs
  # only open the my-* mods; my-workspace-status shows the branch's GitHub PR (pr-status.js);
  # my-spaces also shows each space's PR state after ahead/behind (pr-badges.js).
  # `herdr-app check` then fails the build on a name the appended code needs from main.js's
  # imports and no longer finds.
  herdrAppCloneFileNames = {
    agents = [ ];
    worktree = [ ];
    menu = [ ];
    new-menu = [ ];
    spaces = [ ];
    workspace-status = [ ];
    tabs = [
      "win-close.svg"
      "win-max.svg"
      "win-min.svg"
      "win-restore.svg"
    ];
  };
  herdrAppClones = pkgs.runCommand "herdr-app-clones" { nativeBuildInputs = [ pkgs.coreutils ]; } ''
    export HOME="$TMPDIR" HERDR_APP_HOME="$TMPDIR/herdr-app-home"
    # The build sandbox has no Wayland socket and no host fontconfig state, so GPUI's
    # text system can't resolve any font for `herdr-app check` unless pointed at one
    # explicitly - without this it panics with "failed to resolve font '.SystemUIFont'".
    export FONTCONFIG_FILE="${pkgs.fontconfig.out}/etc/fonts/fonts.conf"
    export XDG_DATA_DIRS="${pkgs.dejavu_fonts}/share"
    mkdir -p "$HERDR_APP_HOME"
    ${herdr-app}/bin/herdr-app >"$TMPDIR/herdr-app.log" 2>&1 &
    pid=$!
    # It seeds its mods on start, before it needs a window; stop it once they are written.
    for _ in $(seq 150); do
      [ -f "$HERDR_APP_HOME/installed.json" ] && [ -f "$HERDR_APP_HOME/mods/worktree/main.js" ] && break
      sleep 0.2
    done
    sleep 1
    kill "$pid" 2>/dev/null || true
    [ -f "$HERDR_APP_HOME/mods/worktree/main.js" ] || { cat "$TMPDIR/herdr-app.log"; echo "herdr-app wrote no mods"; exit 1; }
    mkdir -p "$out"
    ${lib.concatMapStrings (name: ''
      cp -r --no-preserve=mode "$HERDR_APP_HOME/mods/${name}" "$out/my-${name}"
      patch --fuzz=0 -p1 -d "$out/my-${name}" < ${./herdr-app/patches + "/${name}.patch"}
      ${
        lib.optionalString (builtins.pathExists (./herdr-app/mod-files + "/${name}")) ''
          cat ${./herdr-app/mod-files + "/${name}"}/*.js >> "$out/my-${name}/main.js"
        ''
      }${herdr-app}/bin/herdr-app check "$out/my-${name}"
    '') (builtins.attrNames herdrAppCloneFileNames)}
    # herdr-automations' panel is patched in its package; check it against this herdr-app too.
    cp -r --no-preserve=mode ${herdr-automations}/share/herdr-app/mods/automations "$TMPDIR/automations"
    ${herdr-app}/bin/herdr-app check "$TMPDIR/automations"
  '';
  herdrAppCloneFiles = lib.concatMapAttrs (
    name: extra:
    lib.listToAttrs (
      map
        (file: {
          name = "herdr-app/mods/my-${name}/${file}";
          value = {
            source = "${herdrAppClones}/my-${name}/${file}";
            force = true;
          };
        })
        (
          [
            "main.js"
            "mod.json"
          ]
          ++ extra
        )
    )
  ) herdrAppCloneFileNames;
  # A user keys.json replaces herdr-app's whole default map, so the defaults are repeated here.
  herdrAppKeys =
    let
      # Nix strings have no \u escapes; decode the JSON escape instead.
      send = escape: "send:" + builtins.fromJSON ''"${escape}"'';
    in
    {
      global = {
        "cmd-q" = "app.quit";
        "cmd-h" = "app.hide";
        "cmd-alt-h" = "app.hide_others";
        "cmd-t" = "tab.new";
        "cmd-w" = "tab.close";
        "ctrl-tab" = "tab.next";
        "ctrl-shift-tab" = "tab.prev";
        "cmd-shift-]" = "tab.next";
        "cmd-shift-[" = "tab.prev";
        "cmd-alt-]" = "space.next";
        "cmd-alt-[" = "space.prev";
        "cmd-]" = "agent.next";
        "cmd-[" = "agent.prev";
        "cmd-shift-l" = "layout.switch";
        "cmd-n" = "space.new";
        "cmd-p" = "mod.open:picker";
        "cmd-shift-p" = "app.palette";
        "cmd-," = "app.settings";
        "cmd-d" = "pane.split:right";
        "cmd-shift-d" = "pane.split:down";
        "cmd-shift-w" = "pane.close";
        "cmd-shift-enter" = "pane.zoom";
        "cmd-alt-left" = "pane.go:left";
        "cmd-alt-right" = "pane.go:right";
        "cmd-alt-up" = "pane.go:up";
        "cmd-alt-down" = "pane.go:down";
        "cmd-alt-shift-left" = "pane.swap:left";
        "cmd-alt-shift-right" = "pane.swap:right";
        "cmd-alt-shift-up" = "pane.swap:up";
        "cmd-alt-shift-down" = "pane.swap:down";
        "f2" = "tab.rename";
        "shift-f2" = "space.rename";
        "cmd-/" = "app.help";
        "cmd-shift-/" = "app.help";
        "cmd-b" = "layout.toggle:sidebar";
        "cmd-=" = "app.zoom_in";
        "cmd-+" = "app.zoom_in";
        "cmd--" = "app.zoom_out";
        "cmd-0" = "app.zoom_reset";
      }
      // lib.listToAttrs (
        lib.concatMap (
          n:
          let
            i = toString n;
          in
          [
            (lib.nameValuePair "cmd-${i}" "tab.select:${i}")
            (lib.nameValuePair "ctrl-${i}" "space.select:${i}")
          ]
        ) (lib.range 1 9)
      )
      // herdrAppPrefixKeys;
      terminal = {
        "cmd-c" = "terminal.copy";
        "cmd-v" = "terminal.paste";
        "ctrl-v" = "terminal.paste_image";
        "alt-left" = send ''\u001bb'';
        "alt-right" = send ''\u001bf'';
        "alt-backspace" = send ''\u0017'';
        "cmd-left" = send ''\u0001'';
        "cmd-right" = send ''\u0005'';
        "cmd-backspace" = send ''\u0015'';
        # Terminal only: a global ctrl-a fires too, and mod.open toggles the popup shut again.
        "ctrl-a" = "mod.open:prefix";
      };
    };
  # Same slot mapping as Stylix's Ghostty target, so herdr-app terminals match Ghostty.
  herdrAppTheme = with config.lib.stylix.colors.withHashtag; {
    background = base00;
    foreground = base05;
    cursor = base05;
    selection = base02;
    ansi = [
      base00
      base08
      base0B
      base0A
      base0D
      base0E
      base0C
      base05
      base03
      base08
      base0B
      base0A
      base0D
      base0E
      base0C
      base07
    ];
  };
  # `herdr --skill` prints herdr's bundled agent skill file and is the
  # documented extraction point for this (see `herdr --help`); prefer it over
  # reading the skill file out of the source tree directly, since that
  # in-tree path has already moved once across herdr releases (root
  # SKILL.md -> skills/herdr/SKILL.md as of v0.8.0) while the CLI flag is a
  # stable contract.
  herdr-skill = pkgs.runCommand "herdr-skill" { } ''
    mkdir -p $out
    ${herdr}/bin/herdr --skill > $out/SKILL.md
  '';
in

{
  home.packages = [
    herdr
    herdr-app
    herdr-core
    herdr-automations
  ];

  # Per-file links keep the herdr-app mod folders writable; it writes jsconfig.json and .d.ts there.
  xdg.configFile =
    herdrAppModFiles
    // herdrAppCloneFiles
    // {
      "herdr/config.toml".source = (pkgs.formats.toml { }).generate "herdr-config.toml" herdrConfig;

      "herdr-app/keys.json" = {
        text = builtins.toJSON herdrAppKeys;
        force = true;
      };
      "herdr-app/themes/stylix.json".text = builtins.toJSON herdrAppTheme;
      "herdr-app/mods/cairn" = {
        source = "${cairn-herdr-mod}/mods/cairn";
        recursive = true;
        force = true;
      };
      "herdr-app/mods/scree" = {
        source = "${scree-herdr-mod}/mods/scree";
        recursive = true;
        force = true;
      };
      "herdr-app/mods/automations" = {
        source = "${herdr-automations}/share/herdr-app/mods/automations";
        recursive = true;
        force = true;
      };

      # force: replaces the files `herdr-app do layout.clone` first wrote.
      "herdr-app/layouts/my-layout.json" = {
        source = ./herdr-app/my-layout.json;
        force = true;
      };
    };

  # herdr-app does not draw an svg that is a symlink into the store; the built-in mods ship real files.
  home.activation.herdrAppModIcons = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    for mod in cairn scree automations; do
      for icon in "${config.xdg.configHome}/herdr-app/mods/$mod"/*.svg; do
        [ -L "$icon" ] || continue
        run cp --remove-destination --no-preserve=mode "$(readlink -f "$icon")" "$icon"
      done
    done
  '';

  # herdr-app rewrites settings.json (zoom, Settings screen), so merge only theme, font, ui_font
  # and sounds.enabled into it. The attention-sound mod plays the sounds instead.
  home.activation.herdrAppSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="${config.xdg.configHome}/herdr-app/settings.json"
    run mkdir -p "$(dirname "$settings")"
    [ -s "$settings" ] || run sh -c 'echo "{}" > "$1"' _ "$settings"
    tmp="$(mktemp)"
    ${pkgs.jq}/bin/jq --arg font ${lib.escapeShellArg config.stylix.fonts.monospace.name} \
      '.theme = "stylix" | .font = $font | .ui_font = $font | .sounds.enabled = false' "$settings" > "$tmp"
    # cp onto the existing file keeps its owner and mode; mv would leave mktemp's 0600.
    run cp "$tmp" "$settings"
    rm -f "$tmp"
  '';

  # The herdr-app panel and agents edit automations.yaml, so it is seeded once, not linked.
  # Without `backend: hc` runs would start in the herdr TUI server instead of the app.
  home.activation.herdrAutomationsConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    file=${lib.escapeShellArg "${herdrAutomationsConfigDir}/automations.yaml"}
    if [ ! -e "$file" ]; then
      run mkdir -p "$(dirname "$file")"
      run sh -c 'printf "backend: hc\nautomations: []\n" > "$1"' _ "$file"
    fi
  '';

  # The scheduler. `daemon --standby` is what `herdr-automations service install` runs: it
  # waits out another scheduler's lock instead of exiting, so KeepAlive does not respawn it.
  launchd.agents.herdr-automations = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      Label = herdrAutomationsLaunchdLabel;
      ProgramArguments = [
        "${herdr-automations}/bin/herdr-automations"
        "daemon"
        "--standby"
      ];
      EnvironmentVariables = herdrAutomationsEnv;
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/herdr-automations.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/herdr-automations.log";
    };
  };

  systemd.user.services.herdr-automations = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit.Description = "herdr-automations scheduler";
    Service = {
      ExecStart = "${herdr-automations}/bin/herdr-automations daemon --standby";
      Environment = lib.mapAttrsToList (name: value: "${name}=${value}") herdrAutomationsEnv;
      Restart = "always";
      RestartSec = 10;
    };
    Install.WantedBy = [ "default.target" ];
  };

  # `herdr integration install pi`/`claude` would normally drop these files
  # itself and (for claude) rewrite settings.json to add the SessionStart
  # hook below. That rewrite can't run here since programs.claude-code owns
  # settings.json as a read-only Nix store symlink, so both halves are
  # reproduced declaratively instead: the asset files come straight from
  # herdr's source tree (kept in sync by bumping the herdr flake input), and
  # the hook wiring lives alongside our other SessionStart hooks below.
  home.file.".pi/agent/extensions/herdr-agent-state.ts".source =
    "${inputs.herdr}/src/integration/assets/pi/herdr-agent-state.ts";

  home.file.".claude/hooks/herdr-agent-state.sh" = {
    source = "${inputs.herdr}/src/integration/assets/claude/herdr-agent-state.sh";
    executable = true;
  };

  # herdr-core worker templates (`hc templates`). Each fixes the program, model and
  # permission mode, so a caller such as the pipecat-herdr voice agent picks a name and
  # supplies only the task.
  home.file.".config/herdr-core/templates/claude-sonnet.md".source =
    ./herdr-core-templates/claude-sonnet.md;
  home.file.".config/herdr-core/templates/claude-opus.md".source =
    ./herdr-core-templates/claude-opus.md;
  home.file.".config/herdr-core/templates/claude-plan.md".source =
    ./herdr-core-templates/claude-plan.md;

  programs.claude-code.skills = {
    herdr = "${herdr-skill}";
    herdr-core = "${herdr-core}/share/skills/herdr-core/herdr-core";
    herdr-automations = "${herdr-automations}/share/skills/herdr-automations";
  };
}
