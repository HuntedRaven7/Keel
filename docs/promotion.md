# Promotion

Status: **planned**. The branches `testing` (default) and `stable` exist. The build and promotion workflows are not implemented on this branch (in PR #30). See [ADR 0004](adr/0004-testing-stable-branch-model.md).

## Model

| Branch | Image tags |
|---|---|
| `testing` | `:testing`, `:testing-YYYYMMDD` (older testing images kept) |
| `stable` | `:stable` (a copy of the tested `:testing` digest, not a rebuild), dated stable tags, a stable GitHub Release |

1. Changes land on `testing` through reviewed PRs (PRs target `testing`). PR builds do not push.
2. Stable is promoted by a PR from `testing` to `stable`, as Dakota does. Never push directly to `stable`.
3. The promotion PR is gated on a passing VM boot smoke test (QEMU/KVM).
4. There is no automatic rollback. Roll back by reverting through a PR.

Copying keeps the signed, smoke-tested image: cosign signatures are digest-scoped ([ADR 0004](adr/0004-testing-stable-branch-model.md)).

Pipeline implementation: (in PR #30).

Agent steps: `.agents/skills/promote-to-stable/SKILL.md`.
