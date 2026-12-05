/**
 * Loads Claude Code project skills (<repo>/.claude/skills) into pi.
 *
 * pi's global `skills` setting only takes absolute or home paths, and its own
 * project discovery looks at .pi/skills and .agents/skills, so a repo's
 * .claude/skills is never seen. This walks from cwd up to the git root (or
 * filesystem root outside a repo), like pi does for .agents/skills, and
 * contributes each .claude/skills directory it finds. Skipped for untrusted
 * projects, since a skill is instructions the agent will follow.
 */

import { existsSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { homedir } from "node:os";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function projectClaudeSkills(pi: ExtensionAPI) {
  pi.on("resources_discover", async (event, ctx) => {
    if (!ctx.isProjectTrusted()) return;

    // ~/.claude/skills is already in settings.json; don't register it twice.
    const globalDir = resolve(homedir(), ".claude", "skills");
    const skillPaths: string[] = [];

    let dir = resolve(event.cwd);
    for (;;) {
      const candidate = join(dir, ".claude", "skills");
      if (
        candidate !== globalDir &&
        existsSync(candidate) &&
        statSync(candidate).isDirectory()
      ) {
        skillPaths.push(candidate);
      }
      if (existsSync(join(dir, ".git"))) break;
      const parent = dirname(dir);
      if (parent === dir) break;
      dir = parent;
    }

    return skillPaths.length ? { skillPaths } : undefined;
  });
}
