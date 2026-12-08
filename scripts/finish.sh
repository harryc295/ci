#!/usr/bin/env bash
# For each repo: wait for the gates PR checks, merge if the required checks pass and the PR only adds the caller,
# then require those checks. Secrets and audit are always required; a strict caller also requires quality.
# Fails closed: anything it cannot read or confirm is reported as NOT MERGED.
set -uo pipefail
owner=harryc295
for repo in "$@"; do
  R="$owner/$repo"
  # Same-repo PRs only: a fork can open a PR from its own branch named ci/gates.
  pr=$(gh pr list -R "$R" --head ci/gates --state open --json number,isCrossRepository --jq '[.[]|select(.isCrossRepository|not)][0].number // empty')
  [ -z "$pr" ] && { echo "$repo: no open PR"; continue; }
  # Pin one head commit: the caller is read at it, and the merge only goes ahead if the PR is still on it.
  head=$(gh pr view "$pr" -R "$R" --json headRefOid --jq .headRefOid)
  if ! [[ "$head" =~ ^[0-9a-f]{40}$ ]] \
    || ! caller=$(gh api "repos/$R/contents/.github/workflows/gates.yml?ref=$head" --jq .content | base64 -d); then
    echo "$repo: NOT MERGED could not read the caller on ci/gates pr=$pr"; continue
  fi
  names='"gates / secrets","gates / audit"'
  count=2
  if printf '%s\n' "$caller" | grep -qiE '^[[:space:]]*strict:[[:space:]]*true[[:space:]]*(#.*)?$'; then
    names="$names,\"gates / quality\""
    count=3
  elif printf '%s\n' "$caller" | grep -v '^[[:space:]]*#' | grep -viE '^[[:space:]]*strict:[[:space:]]*false[[:space:]]*(#.*)?$' | grep -qi 'strict'; then
    # Any other spelling (inline map, quoted key) could be strict: refuse rather than guess.
    echo "$repo: NOT MERGED caller sets strict in a form this script does not read pr=$pr"; continue
  fi
  # Wait until every required check has reported and none is pending. Quality can run 20 min; wait up to 25.
  for i in $(seq 1 100); do
    st=$(gh pr checks "$pr" -R "$R" --json name,bucket --jq "[.[]|select(.name as \$n|[$names]|index(\$n))|.bucket]|join(\",\")" 2>/dev/null)
    n=$(printf '%s' "$st" | awk -F, '{print NF}'); n=${n:-0}
    case "$st" in ""|*pending*) sleep 15;; *) [ "$n" -ge "$count" ] && break || sleep 15;; esac
  done
  want=$(printf 'pass,%.0s' $(seq 1 "$count")); want=${want%,}
  q=$(gh pr checks "$pr" -R "$R" --json name,bucket --jq '[.[]|select(.name=="gates / quality")|.bucket]|join(",")' 2>/dev/null)
  files=$(gh pr view "$pr" -R "$R" --json files --jq '[.files[].path]|join(",")')
  if [ "$st" != "$want" ] || [ "$files" != ".github/workflows/gates.yml" ]; then
    echo "$repo: NOT MERGED required=$st files=$files quality=$q pr=$pr"; continue
  fi
  if ! gh pr merge "$pr" -R "$R" --squash --delete-branch --match-head-commit "$head" >/dev/null 2>&1; then
    echo "$repo: NOT MERGED gh pr merge failed pr=$pr"; continue
  fi
  def=$(gh api "repos/$R" --jq .default_branch)
  if gh api "repos/$R/branches/$def/protection" >/dev/null 2>&1; then
    # Protection exists: add the checks, keep every other setting.
    printf '{"contexts":[%s]}' "$names" \
      | gh api -X POST "repos/$R/branches/$def/protection/required_status_checks/contexts" --input - >/dev/null 2>&1 \
      && prot=protected || prot=PROTECTION-FAILED
  else
    printf '{"required_status_checks":{"strict":false,"contexts":[%s]},"enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}' "$names" \
      | gh api -X PUT "repos/$R/branches/$def/protection" --input - >/dev/null 2>&1 && prot=protected || prot=PROTECTION-FAILED
  fi
  echo "$repo: merged, $prot, required=$count checks, quality=$q"
done
