# SessionStart and SessionEnd hook: label the herdr terminal with the Claude session running
# in it, so a reader can find the transcript. The pi counterpart is
# ../pi-extensions/herdr-session-label.ts; both write the same three labels.
#
# Prints nothing: SessionStart output becomes part of the session's context. A failing hc
# call is ignored, because a missing label must never disturb the agent.

input=$(cat)

[ -n "${HC_TERMINAL_ID:-}" ] || exit 0 # not in a herdr terminal
# A `claude -p` or SDK session started inside the agent inherits the terminal id.
[ "${CLAUDE_CODE_ENTRYPOINT:-}" = cli ] || exit 0

field() { jq -r --arg key "$1" '.[$key] // empty' <<<"$input"; }

[ -z "$(field agent_id)" ] || exit 0 # a subagent
session=$(field session_id)
[ -n "$session" ] || exit 0

case $(field hook_event_name) in
SessionStart)
  hc label "$HC_TERMINAL_ID" \
    agent.name=claude-code \
    agent.session="$session" \
    agent.transcript="$(field transcript_path)" >/dev/null 2>&1 || true
  ;;
SessionEnd)
  # Only take down our own labels, never those of a session that has since replaced us.
  current=$(hc get "$HC_TERMINAL_ID" --json 2>/dev/null | jq -r '.labels["agent.session"] // empty') || exit 0
  [ "$current" = "$session" ] || exit 0
  hc label "$HC_TERMINAL_ID" agent.name= agent.session= agent.transcript= >/dev/null 2>&1 || true
  ;;
esac
