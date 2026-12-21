# Usage: review-spawner REPO... (local checkouts). A PR whose review worktree exists is skipped.
# Runs as a herdr-automations gate: exit 75 skips the automation's own agent, any other exit toasts.

space_name=reviews
model=opus
max_age_days=7
# The gate is killed at 60 s; start no new PR after this many seconds and leave it for the next run.
budget_seconds=30

skip=75

if ! herdr-app ls >/dev/null 2>&1; then
  echo "herdr-app is not running; trying again next time"
  exit "$skip"
fi

# The system ssh reaches the keychain and the ssh-agent; a Nix openssh on PATH may not.
if [[ -x /usr/bin/ssh ]]; then
  export GIT_SSH_COMMAND=/usr/bin/ssh
fi

since=$(date -d "$max_age_days days ago" +%F)
# The PR's own .claude/settings.json could hold hooks; load only user and managed settings.
argv=$(jq -cn --arg model "$model" '["claude", "--model", $model, "--setting-sources", "user"]')

spawn() {
  local main=$1 number=$2 branch=$3
  local name path space task
  name="review-$(sed -E 's/[^A-Za-z0-9._-]+/-/g; s/^-+//; s/-+$//' <<<"$branch")"
  path="$HOME/.herdr/worktrees/$(basename "$main")/$name"
  [[ -e $path ]] && return 0
  ((SECONDS < budget_seconds)) || return 0

  echo "PR #$number ($branch): creating $path"
  git -C "$main" fetch --quiet origin "+refs/pull/$number/head:refs/remotes/origin/pr/$number" || return 1
  git -C "$main" worktree add --quiet -B "$name" "$path" "refs/remotes/origin/pr/$number" || return 1
  if [[ -f $main/CLAUDE.local.md ]]; then
    cp "$main/CLAUDE.local.md" "$path/CLAUDE.local.md"
  fi

  task="/maintainer-review $number"
  space=$(herdr-app ls | jq -r --arg name "$space_name" 'first(.spaces[] | select(.name == $name) | .id) // empty')
  if [[ -z $space ]]; then
    herdr-app "do" space.new --name "$space_name" --folder "$path" --tab "$name" \
      --argv "$argv" --task "$task" --focus false >/dev/null || return 1
  else
    herdr-app "do" tab.new --space "$space" --name "$name" --folder "$path" \
      --argv "$argv" --task "$task" --focus false >/dev/null || return 1
  fi
}

status=$skip
for repo in "$@"; do
  main=$(dirname "$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)")
  # origin may use an ssh host alias, which gh cannot map to a repository, so pass owner/name.
  slug=$(git -C "$main" remote get-url origin | sed -E 's#\.git$##; s#^.*[:/]([^/]+/[^/]+)$#\1#')
  git -C "$main" worktree prune

  prs=$(gh pr list --repo "$slug" --state open --limit 100 \
    --search "review-requested:@me -is:draft -author:@me created:>=$since" \
    --json number,headRefName,author \
    --jq '.[] | select((.author.is_bot | not) and (.author.login | test("(^|-)bot([-_]|$)") | not))
          | [.number, .headRefName] | @tsv') || {
    echo "$slug: gh pr list failed" >&2
    status=1
    continue
  }

  while IFS=$'\t' read -r number branch; do
    [[ -n $number ]] || continue
    spawn "$main" "$number" "$branch" </dev/null || {
      echo "PR #$number ($branch): failed" >&2
      status=1
    }
  done <<<"$prs"
done
exit "$status"
