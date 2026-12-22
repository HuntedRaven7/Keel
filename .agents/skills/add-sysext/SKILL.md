---
name: add-sysext
description: Add a new systemd sysext (for example Docker, k3s, Tailscale, NetBird) to Keel, published to GitHub Releases. Use when asked to create or change a sysext.
---

# add-sysext

Status: sysexts are planned. Epic #6, CI #21, version matching #5 (undecided, ADR 0005). Check what exists before starting.

1. Find or create the issue for the sysext (see `create-issue`). Existing: #15 Docker, #16 rootless Docker, #17 k3s, #18 kubeadm/kubelet/kubectl, #19 Tailscale, #20 NetBird.
2. Read `docs/sysexts.md` and ADR 0002. Sysexts stay out of the main image.
3. Base the element on Dakota's `docker.bst` and `files/docker/` and on projectbluefin/dakota#2206. Reuse Dakota's `files/sysext-catalog/` where it fits (NetBird has a `netbird.service` there). Exact Keel paths: planned.
4. Requirements for every sysext:
   - Units are disabled by preset. The matching `ujust` recipe enables them.
   - Include `extension-release` metadata. The match key (`SYSEXT_LEVEL` or `VERSION_ID`) is undecided, see ADR 0005. Follow the ADR once it is Accepted.
   - Must coexist with Podman. Docker, k3s and kubeadm should coexist with each other. If not, document the limit and warn in the `ujust` recipe.
   - Kubernetes sysexts need swap off. Keel ships no zram by default.
5. Add install and remove recipes with `add-ujust-recipe`.
6. CI (planned, #21): build, boot a VM, merge and unmerge, check a mismatched level is refused, publish to Releases.
7. Update `docs/sysexts.md` and `CHANGELOG.md` (see `update-docs`).
8. Run `shellcheck` on scripts. Open a PR with `Refs #N`. Do not merge.
