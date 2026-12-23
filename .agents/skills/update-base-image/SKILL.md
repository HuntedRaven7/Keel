---
name: update-base-image
description: Update or change the Dakota base, BuildStream junction, kernel or rechunk stage of the Keel image. Use for base image bumps and base-level changes.
---

# update-base-image

Status: the Dakota junction and base build exist in PR #27 (issue #3). Paths below that do not exist yet are marked planned.

1. Reference issue #3 (see `create-issue` if a new one is needed). Read `docs/architecture.md` and ADR 0001.
2. Dakota is pulled in through a BuildStream junction pinned at a known-green commit (see tuna-os/bst-image-template). Junction file path: `elements/dakota.bst` (PR #27).
3. To bump Dakota: find the latest green Dakota commit and run `just update-dakota` (updates both `url` and `ref`), then build locally or in CI. Note what changed upstream in the PR.
4. Keep the image headless. Do not add desktop environment elements.
5. Kernel changes are tied to ZFS (ADR 0006, Proposed) and the NVIDIA image (ADR 0003). Check both before changing the kernel.
6. The Containerfile does rechunk and post-process only (needed for OTA deltas). The main image comes from BuildStream.
7. Build x86_64 now; aarch64 later (#35).
8. PR builds do not push. Merging to `testing` builds `:testing`. Do not promote in the same PR (see `promote-to-stable`).
9. Update `docs/architecture.md` and `CHANGELOG.md`. Open a PR. Do not merge.
