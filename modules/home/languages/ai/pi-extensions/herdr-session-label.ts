/**
 * Labels the herdr terminal with the pi session running in it, so a reader can find the
 * session file. The Claude Code counterpart is ../hooks/herdr-session-label.sh; both write
 * the same three labels.
 */

import { execFile } from "node:child_process";
import { promisify } from "node:util";

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const run = promisify(execFile);

export default function herdrSessionLabel(pi: ExtensionAPI) {
  const terminal = process.env["HC_TERMINAL_ID"];
  if (!terminal) return;

  // A failed hc call is ignored: a missing label must never disturb the agent.
  const hc = (...args: string[]) =>
    run("hc", args, { timeout: 5000 }).then(
      (result) => result.stdout,
      () => "",
    );
  const label = (name: string, session: string, transcript: string) =>
    hc("label", terminal, `agent.name=${name}`, `agent.session=${session}`, `agent.transcript=${transcript}`);

  // Headless modes (print, json, rpc) are usually started from inside another agent's
  // terminal, and would take over its labels.
  pi.on("session_start", async (_event, ctx) => {
    if (ctx.mode !== "tui") return;
    const session = ctx.sessionManager.getSessionId();
    const transcript = ctx.sessionManager.getSessionFile();
    // An in-memory session has no file: an empty value removes the key.
    await label("pi", session, transcript ?? "");
  });

  pi.on("session_shutdown", async (_event, ctx) => {
    if (ctx.mode !== "tui") return;
    let current: unknown;
    try {
      current = JSON.parse(await hc("get", terminal, "--json")).labels?.["agent.session"];
    } catch {
      return;
    }
    // Only take down our own labels, never those of a session that has since replaced us.
    if (current === ctx.sessionManager.getSessionId()) await label("", "", "");
  });
}
