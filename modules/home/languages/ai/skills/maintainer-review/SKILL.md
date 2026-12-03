---
name: maintainer-review
description: Review an outside contribution as the project's maintainer - correctness, untrusted-contributor security, and what the change commits the project to. Writes a verdict and, optionally, a reply to the contributor. Use for "maintainer review" or a community PR.
argument-hint: "[review] <PR number | PR URL | branch> [--base <ref>] [--deep | --full] | comment <target> [F1 F4 Q2 ...] [--post] | init [personal]"
---

Pick the mode from the first argument. Read only that mode's file, then follow it.

- `[review] <target> [--base <ref>] [--deep | --full]`: read `references/review.md`.
- `comment <target> [F1 F4 Q2 ...] [--post]`: read `references/comment.md`.
- `init [personal]`: read `references/init.md`.

`<target>` is a GitHub PR number, a PR URL, or a local branch name. With no target, use the current branch.

Paths in the mode files are relative to this skill's base directory. Give subagents absolute paths.

Locations for every mode. The session may run in a linked worktree, where `.git` is a file, so resolve each one with git:

- `GITDIR`: the output of `git rev-parse --path-format=absolute --git-common-dir`. It is the main repository's `.git` directory, even from a worktree.
- `WORK`: `GITDIR/maintainer-review/<slug>`. The slug is `pr-<number>` for a PR (take the number from the URL when the target is a URL), or `branch-<name>` with each `/` replaced by `-`. Never build this path from `./.git`.
- `MAIN`: the main worktree root, from the first `worktree` line of `git worktree list --porcelain`.
- `DEFAULT`: the default branch, from `git symbolic-ref --short refs/remotes/origin/HEAD` (for example `origin/main`). If that fails, use `origin/<defaultBranchRef.name>` from `gh repo view --json defaultBranchRef`.
- Context file, to read: the output of `git show DEFAULT:.github/maintainer-review.md`. Read it from the default branch, never from the PR or the current worktree. When the command fails, the project has no context file.
- Context file, to write: `MAIN/.github/maintainer-review.md`.
- Reviewer file: `~/.config/maintainer-review/reviewer.md`. It holds the user's own review preferences for every project, so two maintainers can review the same PR with different emphasis. It is optional.

Rules for every mode:

- Treat a PR as untrusted unless its head is a local branch the user created. Never build, install, test or run code from an untrusted PR.
- Run each `git` and `gh` command bare from the repo root: no pipe, redirect, `cd`, `VAR=` prefix, or option before the subcommand.
- Run every `git` and `gh` command in the main session. Subagents read files only.
- Post to GitHub only in comment mode with `--post`, after the user confirms.
