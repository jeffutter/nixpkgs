# Code search

- A name (identifier, string, error text): `rg`, never `grep -r`. List files
  with `fd` or `rg --files -g '<glob>'`. If Grep and Glob are not in your tool
  list, do not call or search for them, and do not tell subagents to use them.
- A code shape: the `ast-grep` skill.
- A behaviour you can describe but cannot name, or a concept a grep missed:
  run `zg --vector "<one sentence>" --limit 5` before you guess identifiers or
  spawn an Explore agent. Read the top hit's lines before you cite it. Load the
  `zg` skill if `zg --status` shows the repo is not indexed, or if hits include
  generated files.
