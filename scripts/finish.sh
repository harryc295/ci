#!/usr/bin/env bash
# For each repo: wait for the gates PR checks, merge if secrets and audit pass and the PR only adds the caller, then require both checks.
set -uo pipefail
owner=harryc295
for repo in "$@"; do
  R="$owner/$repo"
  pr=$(gh pr list -R "$R" --head ci/gates --state open --json number --jq '.[0].number')
  [ -z "$pr" ] && { echo "$repo: no open PR"; continue; }
  for i in $(seq 1 40); do
    st=$(gh pr checks "$pr" -R "$R" --json name,state --jq '[.[]|select(.name=="gates / secrets" or .name=="gates / audit")|.state]|join(",")' 2>/dev/null)
    case "$st" in *PENDING*|*QUEUED*|*IN_PROGRESS*|"") sleep 15;; *) break;; esac
  done
  q=$(gh pr checks "$pr" -R "$R" --json name,state --jq '[.[]|select(.name=="gates / quality")|.state]|join(",")' 2>/dev/null)
  files=$(gh pr view "$pr" -R "$R" --json files --jq '[.files[].path]|join(",")')
  if [ "$st" = "SUCCESS,SUCCESS" ] && [ "$files" = ".github/workflows/gates.yml" ]; then
    gh pr merge "$pr" -R "$R" --squash --delete-branch >/dev/null 2>&1
    def=$(gh api "repos/$R" --jq .default_branch)
    printf '{"required_status_checks":{"strict":false,"contexts":["gates / secrets","gates / audit"]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}' \
      | gh api -X PUT "repos/$R/branches/$def/protection" --input - >/dev/null 2>&1 && prot=protected || prot=PROTECTION-FAILED
    echo "$repo: merged, $prot, quality=$q"
  else
    echo "$repo: NOT MERGED secrets/audit=$st files=$files quality=$q pr=$pr"
  fi
done
