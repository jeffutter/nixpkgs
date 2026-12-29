# Usage: review-spawner REPO... (local checkouts).
# Runs as a herdr-automations gate: exit 75 skips the automation's own agent, any other exit toasts.
#
# A PR gets a review session when you are asked to review it and have not reviewed it yet, or when
# its head moved past your latest review and either the author re-requested your review, or that
# review requested changes and no commit landed for $quiet_minutes. Each trigger fires once per
# review of yours: a marker under the skill's state directory records it.

model=opus
max_age_days=7
quiet_minutes=60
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

me=$(gh api user --jq .login) || {
  echo "gh api user failed" >&2
  exit 1
}
since=$(date -d "$max_age_days days ago" +%F)
quiet_before=$(($(date +%s) - quiet_minutes * 60))
# The PR's own .claude/settings.json could hold hooks; load only user and managed settings.
argv=$(jq -cn --arg model "$model" '["claude", "--model", $model, "--setting-sources", "user"]')

# Input: the requested-PR array, then the reviewed-PR array. Output: number, branch, head, trigger.
# A PR in both arrays is merged first, so it yields at most one trigger per run.
# shellcheck disable=SC2016
triggers='
  def stamp: gsub("[^0-9TZ]"; "");
  (.[0] | map(. + {requested: true})) + (.[1] | map(. + {requested: false}))
  | group_by(.number)[]
  | (map(.requested) | any) as $requested
  | add
  | select(.state == "OPEN" and (.isDraft | not))
  | select((.author.is_bot | not) and (.author.login | test("(^|-)bot([-_]|$)") | not))
  | ([.latestReviews[]? | select(.author.login == $me and .state != "PENDING")] | last) as $mine
  | (if $mine == null then
       if $requested then "initial" else empty end
     elif ($mine.commit.oid // "") == .headRefOid then empty
     elif $requested then "rerequest-\($mine.submittedAt | stamp)"
     elif $mine.state == "CHANGES_REQUESTED"
          and ((.commits // [] | last | .committedDate // empty | fromdateiso8601) < $quiet_before)
     then "push-\($mine.submittedAt | stamp)"
     else empty end) as $trigger
  | [.number, .headRefName, .headRefOid, $trigger] | @tsv'

# gh pr list --json commits asks for 100 authors of 100 commits of each PR, over GitHub's node limit.
# shellcheck disable=SC2016
search_query='
  query($q: String!) {
    search(type: ISSUE, query: $q, first: 100) {
      nodes {
        ... on PullRequest {
          number headRefName headRefOid isDraft state
          author { login __typename }
          latestReviews(first: 100) { nodes { author { login } state submittedAt commit { oid } } }
          commits(last: 1) { nodes { commit { committedDate } } }
        }
      }
    }
  }'
# Reshape to the gh pr list --json form that $triggers reads.
search_shape='[.data.search.nodes[]
  | . + {author: {login: (.author.login // ""), is_bot: (.author.__typename == "Bot")},
         latestReviews: .latestReviews.nodes,
         commits: [.commits.nodes[].commit]}]'

# Usage: search_prs SLUG QUALIFIERS. Prints a JSON array of open PRs.
search_prs() {
  gh api graphql -f query="$search_query" -f q="repo:$1 is:pr is:open $2" --jq "$search_shape"
}

spawn() {
  local main=$1 gitdir=$2 number=$3 branch=$4 head=$5 trigger=$6
  local marker name path
  marker="$gitdir/maintainer-review/pr-$number/spawned-$trigger"
  [[ -e $marker ]] && return 0
  name="review-$(sed -E 's/[^A-Za-z0-9._-]+/-/g; s/^-+//; s/-+$//' <<<"$branch")"
  [[ $trigger == initial ]] || name="$name-${head:0:7}"
  path="$HOME/.herdr/worktrees/$(basename "$main")/$name"
  [[ -e $path ]] && return 0
  ((SECONDS < budget_seconds)) || return 0

  echo "PR #$number ($branch, $trigger): creating $path"
  git -C "$main" fetch --quiet origin "+refs/pull/$number/head:refs/remotes/origin/pr/$number" || return 1
  git -C "$main" worktree add --quiet -B "$name" "$path" "refs/remotes/origin/pr/$number" || return 1
  if [[ -f $main/CLAUDE.local.md ]]; then
    cp "$main/CLAUDE.local.md" "$path/CLAUDE.local.md"
  fi

  herdr-app "do" space.new --name "$name" --folder "$path" --tab "$name" \
    --argv "$argv" --task "/maintainer-review $number" --focus false >/dev/null || return 1
  mkdir -p "$(dirname "$marker")" && touch "$marker"
}

status=$skip
for repo in "$@"; do
  gitdir=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
  main=$(dirname "$gitdir")
  # origin may use an ssh host alias, which gh cannot map to a repository, so pass owner/name.
  slug=$(git -C "$main" remote get-url origin | sed -E 's#\.git$##; s#^.*[:/]([^/]+/[^/]+)$#\1#')
  git -C "$main" worktree prune

  if ! requested=$(search_prs "$slug" "review-requested:$me -is:draft -author:$me created:>=$since") ||
    ! reviewed=$(search_prs "$slug" "reviewed-by:$me -is:draft -author:$me updated:>=$since") ||
    ! prs=$(jq -rs --arg me "$me" --argjson quiet_before "$quiet_before" "$triggers" \
      <<<"$requested$reviewed"); then
    echo "$slug: listing PRs failed" >&2
    status=1
    continue
  fi

  while IFS=$'\t' read -r number branch head trigger; do
    [[ -n $number ]] || continue
    spawn "$main" "$gitdir" "$number" "$branch" "$head" "$trigger" </dev/null || {
      echo "PR #$number ($branch, $trigger): failed" >&2
      status=1
    }
  done <<<"$prs"
done
exit "$status"
