
## This machine: output rules

A DLP scanner ends the session when output holds a 40+ character opaque run. Span, event and
cursor IDs, long resource names and snapshot URLs all qualify.

- Run pup as one bare call. A pipe or redirect puts it in the sandbox, where it fails. Mask
  inside `--jq`, not with `sed`.
- Pass `--no-envelope` and a narrow `--jq` on every call. The envelope's `metadata.next_cursor`
  is a long base64 run that `--jq` never sees.
- Do not select id, trace_id, span_id or event id fields.
- End every `--jq` filter with
  `| walk(if type == "string" then gsub("[A-Za-z0-9+/=_-]{40,}"; "<ID>") else . end)`.
- Compare long values in code, and print only pass or fail.
- Put these rules in every subagent brief that calls pup.
