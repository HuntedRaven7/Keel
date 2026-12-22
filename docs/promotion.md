# Promotion

Status: **planned**. The default branch is `main` today. Renaming it to `testing` and creating `stable` is tracked in #2 and needs repo-admin action. See [ADR 0004](adr/0004-testing-stable-branch-model.md).

## Model

| Branch | Image tags |
|---|---|
| `testing` | `:testing`, `:testing-YYYYMMDD` (older testing images kept) |
| `stable` | `:stable`, dated stable tags |

1. Changes land on `testing` through reviewed PRs. PR builds do not push.
2. Stable is promoted by a PR from `testing` to `stable`, as Dakota does. Never push directly to `stable`.
3. The promotion PR is gated on a passing VM boot smoke test (QEMU/KVM).
4. There is no automatic rollback. Roll back by reverting through a PR.

Agent steps: `.agents/skills/promote-to-stable/SKILL.md`.
