# Userland defaults

Issue: #12. Files live in `files/userland/`.

| File | Install path | Purpose | Source / reference |
|---|---|---|---|
| `10-keel-prompt.sh` | `/etc/profile.d/10-keel-prompt.sh` | `user@host:path$` prompt (green/blue, `#` for root) and bash-completion loading. Interactive bash only. | Ubuntu default prompt; `projectbluefin/common` `system_files/shared/etc/profile.d/` for placement |
| `20-keel-editor.sh` | `/etc/profile.d/20-keel-editor.sh` | `EDITOR`/`VISUAL` default to `nano`, user override respected. | Keel-specific |
| `10-keel.motd` | `/usr/lib/motd.d/10-keel` | Points to `ujust`. | Keel-specific |
| `10-keel.issue` | `/usr/lib/issue.d/10-keel.issue` | Console banner pointing to `ujust`. | `agetty(8)` |
| `packages.txt` | n/a | bash, bash-completion, git, curl, vim, nano, tmux, btop, jq, rsync, wget, archive tools, lsof, strace, dig (bind-utils), mtr, podman and similar. Fedora-style names, mapping TBD. | issue #12 |

Not included: Distrobox, Cockpit, desktop components. Homebrew is not baked in;
it is meant to arrive on demand through `ujust brew` (issue #12 still asks to
confirm this against the Bluefin server image and `fsdk-containers`; not done
here).

`/etc/profile.d` is under `/etc`, which is writable on an image-based system
but is normally populated from the image on first boot. If Dakota prefers
`/usr/share/factory/etc/profile.d/`, only the install path changes.
