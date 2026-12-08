#!/usr/bin/env bash
# Open a PR adding the gates caller to each repo. Uses the GitHub API only (no clone, no push to the default branch).
# Usage: scripts/rollout.sh <ci-commit-sha> repo1 repo2 ...
set -euo pipefail
sha="$1"; shift
owner=harryc295
branch=ci/gates
caller=$(sed "s/__SHA__/${sha}/" "$(dirname "$0")/../templates/gates-caller.yml")
if printf '%s\n' "$caller" | grep -qiE '^[[:space:]]*strict:[[:space:]]*true'; then
  quality_line="- quality (lint, format, types, tests) also blocks the merge (strict: true)."
else
  quality_line="- quality (lint, format, types, tests) warns only."
fi
for repo in "$@"; do
  def=$(gh api "repos/$owner/$repo" --jq .default_branch)
  if gh api "repos/$owner/$repo/contents/.github/workflows/gates.yml?ref=$def" >/dev/null 2>&1; then
    echo "$repo: gates.yml already on $def, skipped"; continue
  fi
  if gh api "repos/$owner/$repo/git/ref/heads/$branch" >/dev/null 2>&1; then
    echo "$repo: branch $branch already exists, skipped (finish or delete the old one first)"; continue
  fi
  base=$(gh api "repos/$owner/$repo/git/ref/heads/$def" --jq .object.sha)
  gh api "repos/$owner/$repo/git/refs" -f ref="refs/heads/$branch" -f sha="$base" >/dev/null
  gh api -X PUT "repos/$owner/$repo/contents/.github/workflows/gates.yml" \
    -f message="ci: add shared security and quality gates" \
    -f content="$(printf '%s\n' "$caller" | base64 -w0)" -f branch="$branch" >/dev/null
  url=$(gh pr create -R "$owner/$repo" --base "$def" --head "$branch" \
    --title "ci: add shared security and quality gates" \
    --body "Adds the shared gates from harryc295/ci, pinned to ${sha:0:7}.

- secrets (gitleaks) and audit (osv-scanner) block the merge.
${quality_line}

Risk: CI only, no code change. Rollback: delete .github/workflows/gates.yml.")
  echo "$repo: $url"
done
