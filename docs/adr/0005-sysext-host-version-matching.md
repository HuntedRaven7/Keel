# 0005. Sysext and host version matching

- Status: Proposed (needs research)
- Issue: #5

## Context

A sysext must not merge onto a host it was not built for. We need to decide how they match and how to fail safely, including when the host updates before the sysext does.

## Options (from #5)

- `SYSEXT_LEVEL` in extension-release files.
- `VERSION_ID` in extension-release files.
- Build sysexts per image release.

## Questions

- Behavior when the host updates before the sysext.
- How to fail safely (refuse to merge, keep the old sysext, notify).
- Interaction with the update tool (Dakota PR #2206 mechanism or `frostyard/updex`).

## Decision

None yet. #15 mentions `SYSEXT_LEVEL` release metadata and #21 tests that a mismatch is refused, but the choice is not final.
