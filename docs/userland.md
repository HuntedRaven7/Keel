# Userland defaults

Issue: #12. Files live in `files/userland/`.

| File | Install path | Purpose | Source / reference |
|---|---|---|---|
| `10-keel-prompt.sh` | `/usr/share/factory/etc/profile.d/10-keel-prompt.sh` | `user@host:path$` prompt (green/blue, `#` for root) and bash-completion loading. Interactive bash only. | Ubuntu default prompt; `projectbluefin/common` `system_files/shared/etc/profile.d/` for placement |
| `20-keel-editor.sh` | `/usr/share/factory/etc/profile.d/20-keel-editor.sh` | `EDITOR`/`VISUAL` default to `nano`, user override respected. | Keel-specific |
| `10-keel.motd` | `/usr/lib/motd.d/10-keel` | Points to `ujust`. | Keel-specific |
| `10-keel.issue` | `/usr/lib/issue.d/10-keel.issue` | Console banner pointing to `ujust`. | `agetty(8)` |
| `keel-userland.tmpfiles` | `/usr/lib/tmpfiles.d/keel-userland.conf` | `C` entries copy the two profile.d scripts into `/etc/profile.d/` when absent. | `tmpfiles.d(5)` |
| `packages.txt` | n/a | bash, bash-completion, git, curl, vim, nano, tmux, btop, jq, rsync, wget, archive tools, lsof, strace, dig (bind-utils), mtr, podman and similar. Fedora-style names, mapping TBD. | issue #12 |

Not included: Distrobox, Cockpit, desktop components. Homebrew is not baked in;
it is meant to arrive on demand through `ujust brew` (issue #12 still asks to
confirm this against the Bluefin server image and `fsdk-containers`; not done
here).

`/etc` stays user-owned. The profile.d scripts live in
`/usr/share/factory/etc/profile.d/` and tmpfiles `C` entries copy them into
`/etc/profile.d/` when absent, so a factory reset restores the defaults. The
`issue.d` and `motd.d` drop-ins are read-only in `/usr/lib`.

## Install paths

Final install paths, for the base image PR. Mode is 0644.

| Source (`files/userland/`) | Final install path |
|---|---|
| `10-keel-prompt.sh` | `/usr/share/factory/etc/profile.d/10-keel-prompt.sh` |
| `20-keel-editor.sh` | `/usr/share/factory/etc/profile.d/20-keel-editor.sh` |
| `keel-userland.tmpfiles` | `/usr/lib/tmpfiles.d/keel-userland.conf` |
| `10-keel.motd` | `/usr/lib/motd.d/10-keel` |
| `10-keel.issue` | `/usr/lib/issue.d/10-keel.issue` |
| `packages.txt` | not installed |
