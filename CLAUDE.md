# ci

Shared GitHub Actions gates for harryc295 repos. Callers pin this repo by commit SHA.

## Trunk vs leaf

Trunk (Opus review, `/code-review` high plus `security-review`):
- `.github/workflows/gates.yml`: every caller repo runs it; a bug weakens or breaks CI everywhere.
- `.github/workflows/selftest.yml`: proves the gates before callers adopt a new SHA.
- `templates/gates-caller.yml`: copied into every repo; sets triggers and permissions.
- `scripts/rollout.sh`: opens PRs across many repos.
- `scripts/finish.sh`: merges gate PRs and sets branch protection; a bug can merge unchecked code or weaken protection.

Leaf: `README.md`, `LICENSE`, `CLAUDE.md`.

## Rules

- Pin every third-party action to a full commit SHA. Verify every downloaded binary against a SHA-256.
- Keep `permissions: contents: read` and `persist-credentials: false` on every job.
- Run `actionlint .github/workflows/*.yml` before every commit.
- After a change to `gates.yml`, callers keep the old SHA until someone bumps them by PR.
