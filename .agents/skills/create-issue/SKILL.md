---
name: create-issue
description: Create or find a GitHub issue for Keel work before starting. Use at the start of any task that has no issue.
---

# create-issue

1. `export PATH=$PATH:/home/linuxbrew/.linuxbrew/bin`
2. Search first: `gh issue list -R HuntedRaven7/Keel --search "keywords" --state all`. If one fits, use it and stop.
3. Check the epic (#14) and its sections (#2 to #13) for the right parent.
4. Create the issue if the task owner allows new issues:
   `gh issue create -R HuntedRaven7/Keel --title "..." --body-file body.md --label "enhancement,area/..."`
   - Title: short, imperative or noun phrase.
   - Body: one-paragraph goal, a checklist of acceptance items, open questions, and `Parent: #N` for sub-issues.
   - Labels in use: `enhancement`, `epic`, `needs-research`, `area/repo`, `area/base`, `area/ci`, `area/updates`, `area/sysext`, `area/nvidia`, `area/hardware`, `area/network`, `area/installer`, `area/ujust`, `area/userland`, `area/agents`, `area/docs`. Run `gh label list -R HuntedRaven7/Keel` to confirm.
5. Reference the issue in the branch, commits and PR body (`Refs #N`).
6. Do not close issues from agent PRs unless told to.
