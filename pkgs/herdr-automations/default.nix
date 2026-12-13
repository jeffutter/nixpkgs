{
  lib,
  buildGoModule,
  fetchFromGitHub,
  gitMinimal,
  direnv,
  # argv the panel's "Start" button runs when the scheduler is down. null keeps upstream's
  # `herdr-automations service install`, which writes its own launchd or systemd unit.
  serviceStart ? null,
}:

# herdr-automations: a cron scheduler that starts coding agents in herdr or herdr-core.
# Upstream ships three parts, all built from one source tree here:
#   bin/herdr-automations              the Go CLI and scheduler daemon
#   share/herdr-app/mods/automations   the herdr-app side panel, pointed at bin/ above
#   share/skills/herdr-automations     the agent skill that writes automations.yaml
# bin/update refreshes version, hash and vendorHash with nix-update.
buildGoModule (finalAttrs: {
  pname = "herdr-automations";
  version = "0.15.0";

  src = fetchFromGitHub {
    owner = "DnzzL";
    repo = "herdr-automations";
    tag = "v${finalAttrs.version}";
    hash = "sha256-e/4QIZsi1JPJxLrXbWmYP/6sQEX3Do8WhI1nZvdM+yo=";
  };

  vendorHash = "sha256-q8nqhpnF9fZMbpGlqFMm834cWnZMuM9oAkyd9+K8SjM=";

  ldflags = [
    "-s"
    "-X main.Version=${finalAttrs.version}"
  ];

  postPatch = ''
    # Upstream commits a prebuilt release binary at the repo root; never ship it.
    rm -f herdr-automations

    # Under backend: hc the agent is the pane's program, with no shell to run direnv's hook, so
    # .envrc never loads. `direnv exec .` loads it; hc's --cwd makes "." the run's directory.
    substituteInPlace internal/host/hc.go \
      --replace-fail 'argv := append([]string{a.Agent}, agentArgs(a)...)' \
                     'argv := append([]string{"${lib.getExe direnv}", "exec", ".", a.Agent}, agentArgs(a)...)'
    substituteInPlace internal/host/hc_test.go \
      --replace-fail '!= "claude --model' '!= "${lib.getExe direnv} exec . claude --model' \
      --replace-fail '!= "copilot|' '!= "${lib.getExe direnv}|exec|.|copilot|' \
      --replace-fail 'PATH=/n/bin:/usr/bin|pi|Triage' 'PATH=/n/bin:/usr/bin|${lib.getExe direnv}|exec|.|pi|Triage'

    # The panel looks for the CLI on herdr-app's PATH, then ~/.local/bin. Neither holds a
    # Nix-installed binary when the app starts from the Dock, so name the store path.
    substituteInPlace app/mods/automations/main.js \
      --replace-fail 'exec("herdr-automations", ["version"])' \
                     'exec("${placeholder "out"}/bin/herdr-automations", ["version"])' \
      --replace-fail 'return "herdr-automations";' \
                     'return "${placeholder "out"}/bin/herdr-automations";'
  ''
  + lib.optionalString (serviceStart != null) ''
    substituteInPlace app/mods/automations/main.js \
      --replace-fail '(cx) => this.act(cx, ["service", "install"])' \
                     ${lib.escapeShellArg ''
                       (cx) => { this.note = null; cx.spawn(async (cx) => {
                             try { const r = await exec(${builtins.toJSON (builtins.head serviceStart)}, ${builtins.toJSON (builtins.tail serviceStart)}); if (r.code !== 0) throw new Error((r.stderr || r.stdout).trim()); }
                             catch (e) { this.note = String(e.message ?? e); }
                             await this.refresh(cx); }); }''}
  ''
  + ''

    substituteInPlace skills/creating-automations/SKILL.md \
      --replace-fail 'Fallback when Herdr isn'"'"'t installed: `~/.config/herdr-automations/automations.yaml`.' \
                     '`herdr-automations list --json` also prints the path, as `config`.

    This install comes from Nix. The file sets `backend: hc`, so runs open in the Herdr
    desktop app, and home-manager runs the scheduler as a login service. Never run
    `herdr-automations service install|uninstall`, `install-cli` or `herdr plugin install`.
    Under `backend: hc` only `claude`, `codex`, `pi` and `copilot` can be the `agent`, and
    `session:` and `workflow:` are refused. Failures show in the app'"'"'s Automations panel.'
  '';

  nativeCheckInputs = [ gitMinimal ];

  postInstall = ''
    mkdir -p $out/share/herdr-app/mods $out/share/skills
    cp -r app/mods/automations $out/share/herdr-app/mods/automations
    cp -r skills/creating-automations $out/share/skills/herdr-automations
  '';

  meta = {
    description = "Cron-scheduled agent prompts for Herdr and the Herdr desktop app";
    homepage = "https://github.com/DnzzL/herdr-automations";
    license = lib.licenses.mit;
    mainProgram = "herdr-automations";
    platforms = lib.platforms.unix;
  };
})
