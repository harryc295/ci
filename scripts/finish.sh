#!/usr/bin/env bash
# For each repo: wait for the gates PR checks, merge if the required checks pass and the PR only adds the caller,
# then require those checks. Secrets and audit are always required; a strict caller also requires quality.
set -uo pipefail
owner=harryc295
for repo in "$@"; do
  R="$owner/$repo"
  pr=$(gh pr list -R "$R" --head ci/gates --state open --json number --jq '.[0].number')
  [ -z "$pr" ] && { echo "$repo: no open PR"; continue; }
  names='"gates / secrets","gates / audit"'
  count=2
  if gh api "repos/$R/contents/.github/workflows/gates.yml?ref=ci/gates" --jq .content | base64 -d | grep -qE '^[[:space:]]*strict:[[:space:]]*true'; then
    names="$names,\"gates / quality\""
    count=3
  fi
  # Wait until every required check has reported and none is still running.
  for i in $(seq 1 40); do
    st=$(gh pr checks "$pr" -R "$R" --json name,state --jq "[.[]|select(.name as \$n|[$names]|index(\$n))|.state]|join(\",\")" 2>/dev/null)
    n=$(printf '%s' "$st" | awk -F, '{print NF}')
    case "$st" in *PENDING*|*QUEUED*|*IN_PROGRESS*) sleep 15;; *) [ "$n" -ge "$count" ] && break || sleep 15;; esac
  done
  want=$(printf 'SUCCESS,%.0s' $(seq 1 "$count")); want=${want%,}
  q=$(gh pr checks "$pr" -R "$R" --json name,state --jq '[.[]|select(.name=="gates / quality")|.state]|join(",")' 2>/dev/null)
  files=$(gh pr view "$pr" -R "$R" --json files --jq '[.files[].path]|join(",")')
  if [ "$st" = "$want" ] && [ "$files" = ".github/workflows/gates.yml" ]; then
    gh pr merge "$pr" -R "$R" --squash --delete-branch >/dev/null 2>&1
    def=$(gh api "repos/$R" --jq .default_branch)
    printf '{"required_status_checks":{"strict":false,"contexts":[%s]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}' "$names" \
      | gh api -X PUT "repos/$R/branches/$def/protection" --input - >/dev/null 2>&1 && prot=protected || prot=PROTECTION-FAILED
    echo "$repo: merged, $prot, required=$count checks, quality=$q"
  else
    echo "$repo: NOT MERGED required=$st files=$files quality=$q pr=$pr"
  fi
done
