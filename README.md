# ci

Shared CI gates for my repos. One reusable GitHub Actions workflow runs the same checks everywhere.

## What it checks

| Job | Tool | Blocks the merge |
|---|---|---|
| `secrets` | gitleaks, on the commits in the PR or push | Yes |
| `audit` | osv-scanner, on every lockfile and manifest it finds | Yes |
| `quality` | Python: ruff, ruff format, mypy (if configured), pytest. Node: the `lint`, `typecheck` and `test` scripts. Rust: cargo fmt, clippy `-D warnings`, cargo test. | Only with `strict: true` |

The quality job only warns at first, so you can add the gates to an older repo before it is clean. Set `strict: true` once it passes.

## Use it

Add `.github/workflows/gates.yml` to a repo:

```yaml
name: gates
on:
  pull_request:
  push:
    branches: [main, master]
permissions:
  contents: read
jobs:
  gates:
    uses: harryc295/ci/.github/workflows/gates.yml@<commit-sha>
```

Then make `gates / secrets` and `gates / audit` required status checks on the default branch.

## Supply-chain choices

- I pin third-party actions to a full commit SHA.
- The workflow downloads gitleaks and osv-scanner from their GitHub releases and checks each SHA-256 before running it.
- I pin the Python tools to exact versions.
- Every job gets read-only repository permissions and drops the checkout token.
- npm installs run with `--ignore-scripts`.

## Licence

MIT
