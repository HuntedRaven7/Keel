---
name: promote-to-stable
description: Prepare a pull request that promotes the testing branch to stable for Keel. Use when asked to release or promote.
---

# promote-to-stable

Status: the `testing` and `stable` branches exist. CI and the smoke test are planned (issue #4). Read `docs/promotion.md` and ADR 0004 first.

1. Confirm the branches exist and `testing` is green.
2. Confirm the latest `:testing` image passed the VM boot smoke test (QEMU/KVM). Promotion is gated on it.
3. Collect the changelog: move `## [Unreleased]` entries in `CHANGELOG.md` into a dated release heading, in a normal PR to `testing` first.
4. Open a PR from `testing` to `stable` with `gh pr create -R HuntedRaven7/Keel --base stable --head testing`. Title in Conventional Commits form, for example `chore: promote testing to stable`. List the changes since the last promotion.
5. Never push directly to `stable`. Never force push. Do not merge the PR. A human merges it.
6. After the merge, CI copies the tested `:testing` digest to `:stable` and dated stable tags. There is no automatic rollback. To roll back, a human reverts through a new PR.
7. `:stable` is a copy of the tested `:testing` digest, not a rebuild (ADR 0004).
8. Update `docs/promotion.md` if the process changed.
