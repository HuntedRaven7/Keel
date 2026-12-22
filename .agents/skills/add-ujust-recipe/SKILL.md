---
name: add-ujust-recipe
description: Add or change a ujust recipe in Keel (docker, kubernetes, tailscale, netbird, nvidia-mok, brew, update, sysext-status, open-port, close-port).
---

# add-ujust-recipe

Status: ujust recipes are planned (issue #11). Recipe file paths in Keel: planned. Keel copies only the needed parts of projectbluefin/common. `docs/ujust.md` is the recipe reference (owned by the ujust work).

1. Reference issue #11 or a sysext issue.
2. Planned recipes: `docker`, `docker-remove`, `docker-rootless`, `kubernetes` (and remove), `tailscale`, `netbird` (and remove), `nvidia-mok`, `brew`, `update`, `sysext-status`, `open-port`, `close-port`.
3. If a recipe needs root and was not run with it, print exactly: ``This needs `sudo`! Re-run with `sudo !!` or add `sudo` to the command manually.``
4. Sysext recipes fetch the sysext from Keel's GitHub Releases, merge it, enable its units, and for Docker add the user to the `docker` group. Removal undoes this.
5. Kubernetes recipes warn about coexistence limits and swap.
6. Run `shellcheck` on any script the recipe embeds.
7. Update `docs/ujust.md` if the file exists, plus `CHANGELOG.md`. Open a PR with `Refs #N`. Do not merge.
