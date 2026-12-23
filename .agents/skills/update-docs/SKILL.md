---
name: update-docs
description: Update the docs and changelog affected by a change. Required at the end of every agent session in Keel.
---

# update-docs

1. List what you changed: `git diff --stat origin/testing`.
2. Map each change to docs:

   | Change | Doc |
   |---|---|
   | Image, base, build | `docs/architecture.md` |
   | Sysexts | `docs/sysexts.md` |
   | CI, signing, tags | `docs/ci.md` |
   | Branches, promotion | `docs/promotion.md` |
   | Hardware | `docs/hardware.md` |
   | ujust recipes | `docs/ujust.md` |
   | Networking | `docs/network.md` |
   | A decision | new or updated ADR in `docs/adr/` |

   Some of those files are owned by other work streams. If a file does not exist yet, do not create one outside your scope. Say so in the PR.
3. Keep "planned" and "implemented" labels accurate. Change a label only when the thing exists on the branch.
4. For a decision, copy `docs/adr/0000-template.md`, use the next number, and set the status (Proposed, Accepted, Accepted-for-later, Superseded). Never edit an Accepted ADR's decision. Supersede it.
5. Add one short entry under `## [Unreleased]` in `CHANGELOG.md`, in the right section (Added, Changed, Deprecated, Removed, Fixed, Security). Reference the issue.
6. Add new docs to the index in `docs/README.md`.
7. Check relative links resolve.
