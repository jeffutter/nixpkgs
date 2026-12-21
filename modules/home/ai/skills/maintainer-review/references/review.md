# Review mode

End state: `WORK/report.md` holds a verdict and verified findings in the maintainer's voice. The user has read a briefing in chat that explains the change and each finding well enough to triage it without opening the report. Nothing is posted.

Fixed values:

- `SKILL`: the absolute path of this skill's base directory.
- `GITDIR`, `WORK`, `MAIN`, `DEFAULT` and the context file paths: as defined in `SKILL.md` under "Locations". Resolve them in step 1.1.
- `PARENT`: the branch this change is compared against, and the reason it was chosen, from step 1.2 or 1.4. In a stack it is the branch below this one, not `DEFAULT`.
- `BASE` and `HEAD`: the commits from step 1.2 or 1.4. `BASE` is the merge-base of `PARENT` and `HEAD`, so the review covers only this branch's own commits.
- In every command and prompt below, replace `SKILL`, `WORK`, `MAIN`, `DEFAULT`, `PARENT`, `BASE`, `HEAD` and `<...>` with their values.
- Agent calls: use `subagent_type: "maintainer-reviewer"` when that agent type is in your list of available agent types, otherwise `"general-purpose"`. It gives the agent only Read and Bash, which keeps its starting context small. If a call rejects its `model` value, repeat the call without `model`.
- `SELF`: yes when the user wrote the change, from step 1.5. Otherwise no.
- `REVIEWER_FILE`: `~/.config/maintainer-review/reviewer.md`, expanded to an absolute path. It holds the user's own review preferences, for every project.
- Agents write no files. Each agent's final message is a file's content. Save it with the Write tool at the path the step names.

## 1. Resolve the target

1. Resolve `GITDIR`, `WORK`, `MAIN` and `DEFAULT` as `SKILL.md` "Locations" says.
2. For a PR, run these commands:
   - `gh pr view <n> --json number,title,body,author,url,baseRefName,headRefName,headRefOid,isCrossRepository,closingIssuesReferences,comments,reviews`
   - `gh pr checks <n>`. Keep the output even when the exit code is not zero. A non-zero exit means some checks failed or are pending.
   - `gh issue view <k> --json title,body` for each closing issue.
   - `gh repo view --json nameWithOwner` and `git remote -v`. The base remote is the remote whose URL contains that `nameWithOwner`.
   - `git fetch <base remote> <baseRefName> +pull/<n>/head:refs/maintainer-review/pr-<n>`. This fetch checks out nothing.
   - Set `HEAD` to `refs/maintainer-review/pr-<n>`.
   - Set `PARENT` to `<base remote>/<baseRefName>`, reason "PR base branch". With `--base <ref>`, set `PARENT` to `<ref>`, reason "--base".
   - Set `BASE` to the output of `git merge-base PARENT HEAD`.
3. For a PR, find the related PRs in its stack. Stop at 10 PRs.
   - Later PRs: run `gh pr list --state all --base <headRefName> --json number,title,state,headRefName,baseRefName,body`. Repeat with each result's `headRefName`.
   - Earlier PRs: when `baseRefName` is not the default branch, run `gh pr list --state all --head <baseRefName> --json number,title,state,headRefName,baseRefName,body`. Repeat with each result's `baseRefName`.
4. For a branch, or for no target (use the current branch from `git branch --show-current`):
   - Set `HEAD` to the branch.
   - Set `PARENT` with the first case that applies:
     - With `--base <ref>`: `<ref>`, reason "--base".
     - Run `gh pr list --head <branch> --state open --json number,baseRefName,author`. With one result: run `git fetch origin <baseRefName>`, then use `origin/<baseRefName>`, reason "base of open PR #<number>". Also run step 1.3 for that PR.
     - Run `git log --first-parent --simplify-by-decoration --format='%h%x09%D' DEFAULT..<branch>`. The first line is the branch's own tip; skip it. Take the next line that names a branch other than `<branch>` and `origin/<branch>`. Ignore `tag:` entries. When a line names a local branch and a remote branch, use the local one. Use that branch, reason "nearest ancestor branch".
     - Otherwise: `DEFAULT`, reason "no parent branch found".
   - Set `BASE` to the output of `git merge-base PARENT HEAD`.
5. Set `SELF`. Run `gh api user --jq .login`.
   - For a PR, or a branch with an open PR: `SELF` is yes when that login equals the PR `author.login`.
   - For a branch with no PR: run `git config user.email` and `git log --format=%ae BASE..HEAD`. `SELF` is yes when the user wrote most of the commits.
6. If `WORK/report.md` exists, this run is a re-review. Apply section 10 together with the other sections.

## 2. Write the inputs into WORK

1. Run these commands:
   - `git diff --no-ext-diff --stat --output=WORK/stat.txt BASE HEAD`
   - `git diff --no-ext-diff --name-status --output=WORK/files.txt BASE HEAD`
   - `git diff --no-ext-diff --numstat --output=WORK/numstat.txt BASE HEAD`
   - `git diff --no-ext-diff --output=WORK/diff.patch BASE HEAD`
   - `git archive --format=tar --output=WORK/head.tar HEAD`
2. Run `git log --format='%h %an %s' BASE..HEAD`. Write its output to `WORK/log.txt`.
3. Run `rm -rf WORK/src`, then `mkdir -p WORK/src`, then `tar -xf WORK/head.tar -C WORK/src`, then `rm WORK/head.tar`.
4. Write `WORK/meta.md`: target, URL, author, `PARENT` and its reason, `BASE` and `HEAD` hashes, whether the PR is cross-repository, `SELF`, and today's date.
5. Run `git show DEFAULT:.github/maintainer-review.md`. When it succeeds, write its output to `WORK/context-file.md`. When it fails, write the single line `No context file on DEFAULT.` to `WORK/context-file.md`.
   - When `REVIEWER_FILE` exists, run `cp REVIEWER_FILE WORK/reviewer-file.md`. Otherwise write the single line `No reviewer file.` to `WORK/reviewer-file.md`.
6. For a PR, write `WORK/pr.md` with these sections:
   - Title, body, and linked issue titles and bodies.
   - Each comment and review, with its author.
   - The `gh pr checks` output.
   - "Related PRs": for each PR from step 1.3, its number, title, state, base and head branches, and the first 60 lines of its body. Mark this PR's position in the stack.
7. Choose the review size. Run `python3 -I SKILL/scripts/triage.py WORK WORK/numstat.txt`. It writes `WORK/triage.md`. For a re-review, section 10 step 3 runs it again on the changes since the last review.
   - With `--deep` or `--full`: run the full review, sections 3 to 9.
   - When the first line is `mode: light`: run the light review in section 11.
   - Otherwise: run the full review, sections 3 to 9.

## 3. Run the context agent

1. Call one Agent with `model: "haiku"` and this prompt:
   ```
   You are the context agent for maintainer-review. Read SKILL/references/agents/context.md and follow it. WORK=WORK.
   ```
2. Save its final message as `WORK/context.md`.

## 4. Run the reviewer agents

1. Call these five Agents in one message, so they run in parallel. The model in brackets applies with `--deep`.
   - `SEC`, brief `agents/security.md`, model `sonnet`.
   - `COR`, brief `agents/correctness.md`, model `opus` (`fable`).
   - `QUA`, brief `agents/quality.md`, model `sonnet`.
   - `MNT`, brief `agents/maintainability.md`, model `opus` (`fable`).
   - `FIT`, brief `agents/fit-cost.md`, model `sonnet`.
2. Give each Agent this prompt and nothing else. Your own view of the change would anchor the reviewer.
   ```
   You are the <ID> reviewer for maintainer-review. Read SKILL/references/<brief> and SKILL/references/agents/findings-format.md, then follow them. WORK=WORK. SKILL=SKILL.
   ```
3. Save each final message as `WORK/findings-<ID>.md` as it arrives.
4. For a local branch, run tests when all three conditions hold:
   - `WORK/findings-SEC.md` contains `Gate: PASS`.
   - `WORK/pr.md` does not exist, or has no CI results.
   - The repo's README, CONTRIBUTING or CLAUDE.md names a test command.
   Run that command for the touched areas in the worktree that has the branch checked out (`git worktree list --porcelain`). If no worktree has it, skip the tests and say so. Write the command and its result to `WORK/tests.md`.

## 5. Merge and verify the findings

1. Merge findings from different reviewers that describe the same defect. Keep the clearest scenario and code. Keep the strongest basis, in this order: `decision`, `doc`, `code`, `preference`, `judgment`. Keep every `Assumes` claim.
2. Number the merged findings `F1`, `F2`, ... in tier order: must, then should, then optional.
3. Group the must findings. With 10 or fewer, make one group per finding. With more than 10, make one group per file.
4. Call one Agent per group with `model: "sonnet"`, all in one message, with this prompt:
   ```
   You are a verifier for maintainer-review. Read SKILL/references/agents/verifier.md and follow it. WORK=WORK. Findings to verify:
   <the finding blocks, copied verbatim>
   ```
5. Apply each result:
   - CONFIRMED: keep the finding. Mark it verified.
   - REFUTED: remove the finding. List it under "Dropped" in the report, with the verifier's reason.
   - UNCERTAIN: change the finding to should, with low confidence.

## 6. Add figures

1. Pick the findings whose point is structural: a dependency direction changes, a public surface is added, or a data flow moves. Most reviews have none. With none, go to section 7.
2. Check your list of available skills for a diagram skill, for example `diagram-design` or `excalidraw-diagram`. With none, go to section 7. The report text must stand alone without figures.
3. For each picked finding, call one Agent with `subagent_type: "general-purpose"` and `model: "sonnet"`, because it needs the diagram skill. Give it the diagram skill name, the finding block, and the output path `WORK/fig-<n>.png`. Tell it to render a PNG with that skill and to return only the path.

## 7. Write the report

1. Read `SKILL/references/report-template.md`.
2. Choose the verdict:
   - Decline: the change conflicts with a non-goal or the direction, or it costs the project more than it gives, and no change to the PR fixes that.
   - Needs direction decision: the code is acceptable, but merging it commits the project to a choice that nobody has made.
   - Merge after changes: one or more must findings remain, and each one has a fix.
   - Merge: no must findings remain.
3. Add a split proposal in either case:
   - `WORK/findings-FIT.md` has a "Split proposal" section.
   - The hand-written changed lines in `WORK/context.md` exceed its `max_changed_lines` value.
4. Collect the "Questions for the author" and "Questions for the maintainer" from every findings file.
   - Drop each question that `WORK/context.md` already answers.
   - Drop each question whose answer changes no tier and not the verdict.
   - Drop each finding and question that a "Decisions" entry in `WORK/context-file.md` already settles.
   - Merge duplicates. Number author questions `Q1`, `Q2`, ... and maintainer questions `D1`, `D2`, ....
   - When `SELF` is yes, the user is the author: answer each author question that the diff, the log or `WORK/pr.md` settles, and drop it. Keep the rest as `Q` items addressed to the user.
   - Give each `D` question context, options with a concrete example each, and a recommendation, as the template shows. Write the missing parts yourself when a reviewer left them out. Give each `Q` question its quoted source.
5. Fill the template from `WORK/pr.md`, `WORK/context.md`, the findings files, the verifier results and the figures. Write in the maintainer's voice: direct, first person plural for the project ("we would own this"). Write the result to `WORK/report.md`.
   - Copy each finding's code excerpt into its card. Before you copy it, read the cited lines in `WORK/src/` and check that the excerpt matches them.
   - Keep at most 5 optional findings, highest confidence first. Leave the rest out of the report and give their count.
6. If `cairn` is in your list of available skills, read `SKILL/references/cairn.md` and publish `WORK/report.md`.

## 8. Brief the maintainer

Write the briefing in chat. It is the report's decision sheet, the part above the `---` line, so the maintainer can triage without opening the report. Follow this order:

1. One line: "Compared against `PARENT` (<reason>). Rerun with `--base <ref>` if that is wrong."
2. The verdict, and 1-2 sentences on why.
3. What the change does: 3-6 sentences in plain words. Name the PR's place in its stack when there is one.
4. "Decide": each `D` item in full, with its context, options with examples, and recommendation.
5. "Check these assumptions": copied from the report.
6. "Will send": for each must and should finding, one line with its `F` number, title, basis, and the scenario in one sentence. Then each `Q` item in one line. When `SELF` is yes, say that you wrote this change, so the `Q` items are for you too.
7. One line with the count of optional findings, and "see the report".
8. Next steps, one line each:
   - The report path `WORK/report.md`, and the cairn link when step 7.6 published it.
   - Answer a `D` question to change tiers, or tell me which findings to dismiss.
   - When `SELF` is no: `/maintainer-review comment <target> F1 F4 Q2` drafts a PR review with the chosen items as inline comments.
   - When `SELF` is yes: name the worktree that has `HEAD` checked out (`git worktree list --porcelain`), and offer to fix the chosen findings there as new commits. Offer the comment draft only for a PR that other people review.

Use `F`, `Q` and `D` numbers only. Leave reviewer IDs (`COR-2`) and dimension codes out of the chat.

## 9. Apply the maintainer's answers

Run this section only when the user answers a `D` question, dismisses findings, or agrees with you on a different design.

1. For each answer, make only these edits:
   - The finding: change its tier, fix or code when the answer changes them, or set its status to `dismissed` and move it to the "Dismissed" list. Never write the answer's history into the card.
   - "Direction decisions": one dated line with the answer.
   - The decision sheet: remove the answered `D` item or assumption line, and update the finding's row in "Will send".
2. When the agreed answer replaces the PR's approach, not only fixes it:
   - Write one must finding for the rework. Its Fix states the agreed design.
   - Sort every other finding against that design. Move a finding that the rework makes moot into "Why we ask for the rework", with no tier. Turn a finding that still applies into an acceptance criterion of the rework finding, with its fix rewritten for the new design.
   - Mark each claim about the new design that no reviewer or verifier checked as "not reviewed".
3. Change the verdict if the must findings changed.
4. Rewrite `WORK/report.md` with the changes, and record each answer under "Direction decisions". If step 7.6 published the report, publish it again the same way.
5. Ask the user whether to add each answer that states lasting project direction to the "Decisions" section of the context file at `MAIN/.github/maintainer-review.md`. Add only the approved ones, with today's date. Leave the commit to the user.

## 10. Re-review

Apply these changes when step 1.6 found an earlier `WORK/report.md`.

1. Read the earlier report. Take the `HEAD` short hash from its header line.
2. Rename it to `WORK/report-<that hash>.md`.
3. Before section 4, run `git diff --no-ext-diff --output=WORK/since-last.patch <that hash> HEAD`.
   - If the command fails because the hash is gone (the contributor force-pushed), skip this file. Review the full change, and say so in the report header.
   - Otherwise run `git diff --no-ext-diff --numstat --output=WORK/since-last-numstat.txt <that hash> HEAD`, then `python3 -I SKILL/scripts/triage.py WORK WORK/since-last-numstat.txt`. Its result replaces the one from step 2.7: a small follow-up push gets the light review even when the whole change is large.
4. Append this sentence to each reviewer prompt in step 4.2 or 11.1: "Earlier findings are in WORK/report-<hash>.md and the changes since then are in WORK/since-last.patch. Focus on those changes, use the full tree for context, and say for each earlier finding whether it is resolved, still open, or changed."
5. Carry each earlier finding with status `dismissed` or `posted` into the new report with that status. Drop a reviewer's new finding when it repeats a dismissed one.
6. Fill the "Since last review" section of the template.

## 11. Light review

Run this section when step 2.7 chose it. It replaces sections 3 to 6 with one reviewer.

1. Call one Agent with `model: "sonnet"` and this prompt:
   ```
   You are the LITE reviewer for maintainer-review. Read SKILL/references/agents/light.md and SKILL/references/agents/findings-format.md, then follow them. WORK=WORK. SKILL=SKILL.
   ```
2. Save its final message as `WORK/findings-LITE.md`.
3. When its first line starts with `Escalate: yes`, tell the user the reason in one line. Then run the full review from section 3. Step 5 merges `WORK/findings-LITE.md` with the other findings files.
4. Otherwise:
   - Run step 4.4 for tests. Read `Gate: PASS` from `WORK/findings-LITE.md`.
   - Run section 5. Number the findings without merging.
   - Skip section 6.
   - Run sections 7 and 8 with these changes. There is no `WORK/context.md`: take the facts from `WORK/context-file.md` and `WORK/triage.md`. Put `Mode: light (<hand-written lines> lines), rerun with --full for all reviewers.` in the report header and in the first briefing line. Leave out "Outlook" and "Split proposal". With no findings, the briefing is the first line, the verdict, and what the change does.
