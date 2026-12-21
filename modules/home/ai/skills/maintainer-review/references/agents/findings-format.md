# Findings format (all reviewer agents)

`WORK` is the work directory given in your prompt. It holds:

- `WORK/meta.md`: target, `BASE` and `HEAD` commits, PR or branch facts.
- `WORK/pr.md`: PR title, body, author, linked issues, discussion, CI results, and "Related PRs" (the other PRs in the same stack). Missing for a local branch.
- `WORK/context-file.md`: the maintainers' context file. Its "Decisions" section records how the project actually works. Where a decision disagrees with a doc, follow the decision.
- `WORK/reviewer-file.md`: the reviewing maintainer's own preferences and extra checks, the same for every project. Apply each item that fits your brief. Where it disagrees with `WORK/context-file.md` or `WORK/context.md`, the project wins.
- `WORK/context.md`: project direction, non-goals, stable surfaces, conventions, generated files, concerns.
- `WORK/files.txt`, `WORK/stat.txt`, `WORK/diff.patch`, `WORK/log.txt`: the change.
- `WORK/src/`: the full tree at `HEAD`. Read it and search it with `rg`. Never build, install, test or run anything in it.

Rules:

- Review only hand-written files. `WORK/context.md` lists the generated files (`WORK/triage.md` in a light review). Skip them unless your brief names a check for them.
- Every finding shows its code: real lines copied from `WORK/src/` (or a `diff.patch` hunk for removed code), not a description of them.
- Before you claim "unused", "only caller", "nothing else does this" or "a second way to do X", run `rg` across `WORK/src/` and cite what you found.
- Drop a finding you cannot support with code. Put it under "Could not verify" with what would settle it.
- Report a defect once, at its root location. List each repeat only by `path:line`.
- Skip style that a formatter or linter in the repo enforces.
- Read "Related PRs" in `WORK/pr.md`. When a later PR in the stack already fixes a finding, set its tier to optional and fill `Resolved later`. Quote the later PR's body or diff summary.
- The reader knows the system in general but has not looked at this area recently. Before the problem, state the specific mechanism it depends on: what the code does there and why it was built that way, with `path:line`. One to three sentences.
- When a finding depends on behaviour you cannot see in `WORK/src/` (how clients consume the output, what an upstream service returns, how operators run it), write that claim in `Assumes`. A doc that describes such behaviour is still an assumption: docs drift from practice.
- Use no abbreviation that this file does not define.

Your final message is your findings file, in full, in this layout. Write no file. The main session saves it as `WORK/findings-<your ID>.md`.

````markdown
# <reviewer name>

## Findings

### <ID>-<n>: <title that states the effect, for example "One bad header id breaks the whole poll batch">
- Tier: must | should | optional
- Dimension: <one of the dimension codes below>
- Basis: <one of the bases below>
- Assumes: <a claim about behaviour outside WORK/src that the finding needs, or "none">
- Confidence: high | medium | low
- Anchor: `path:line` of the added or changed line that a PR comment should sit on, or "none"
- Scenario: <1-3 sentences: concrete input or situation, the wrong result, and what it costs the project>
- Context: <1-3 sentences: the mechanism the reader needs, with `path:line`. Omit when the scenario and code already make it plain.>
- Code:
  ```<language>
  // <path>:<first line>-<last line>
  <3-12 real lines from WORK/src; cut unrelated lines with "...">
  ```
  <a second excerpt when the defect is two places that disagree>
- Fix: <one sentence, with the existing function, library or pattern to use. When the fix is longer than one line, add a short code sketch with real names, marked "untested".>
- Resolved later: <PR number and evidence, or omit>

## Questions for the author
- <a fact about the change only the author knows>. Quote the text you ask about: > "<quote>" (<where: PR body, a comment by whom, path:line>). When it is the author's own comment with no reply, say that, and do not treat it as a request. Affects: <finding IDs>. If the answer is <X>, <finding> becomes <tier>.

## Questions for the maintainer
- <a project direction choice that only a maintainer can make, not answered in WORK/context.md or the context file's Decisions>
  - Context: <1-3 sentences on the mechanism the choice is about, with `path:line`>
  - Options: 2-3, each with one concrete example of what happens under it.
  - Recommend: <option and one-sentence reason>. Affects: <finding IDs>.

## Could not verify
- <claim> - settle it by: <file to read or command to run>
````

Bases:

- `doc: <path:line> - "<quote>"`: a written project rule.
- `decision: <date> - "<quote>"`: an entry in the "Decisions" section of `WORK/context-file.md`.
- `code`: the problem follows from the code in the finding, with no rule needed.
- `preference: "<item>"`: an item in `WORK/reviewer-file.md`.
- `judgment`: your own view, with no written rule behind it.

Tiers:

- must: blocks the merge. Wrong behaviour, security risk, data loss, a public commitment the project does not want, a license problem, or missing tests for changed behaviour.
- should: fix before merge unless the maintainer accepts it. Drift, duplication, a future change made harder, missing docs.
- optional: a nit, an improvement the contributor may skip, or a problem a later PR in the stack fixes.

A finding with basis `preference` or `judgment` is should or optional, unless it is also a must for one of the reasons above and its scenario shows it.

Dimension codes: SEC security, DEP dependencies and licensing, COR correctness, CMP completeness, TST tests, QUA quality and simplicity, RED readability, CON consistency with existing patterns, MNT maintainability and openness to change, API public surface and compatibility, OWN ownership, RSK long-term risk, FIT intent and scope fit, OPS operational cost and rollout, DOC docs and changelog, HYG PR hygiene, GEN generated code consistency.
