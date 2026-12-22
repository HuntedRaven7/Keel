---
name: add-sysext
description: Add a new systemd sysext (keel-docker, keel-k3s, keel-kubeadm, keel-tailscale, keel-netbird) to Keel, published to GitHub Releases. Use when asked to create or change a sysext.
---

# add-sysext

Status: sysexts are planned. Epic #6, CI #21, version matching ADR 0005 (Accepted). Check what exists before starting.

1. Find or create the issue for the sysext (see `create-issue`). Existing: #15 Docker, #16 rootless Docker, #17 k3s, #18 kubeadm/kubelet/kubectl, #19 Tailscale, #20 NetBird.
2. Read `docs/sysexts.md` and ADR 0002. Sysexts stay out of the main image.
3. Naming: every sysext has the `keel-` prefix. The element is `elements/sysext/keel-<name>.bst`. Its `extension:` variable equals the name (for example `keel-docker`), so `extension-release.keel-docker` matches the image filename, as systemd-sysext requires.
4. Base the element on Dakota's `docker.bst` and `files/docker/` and on projectbluefin/dakota#2206. Reuse Dakota's `files/sysext-catalog/` where it fits (NetBird has a `netbird.service` there). Other Keel paths: planned.
5. Requirements for every sysext:
   - Units are disabled by preset. The matching `ujust` recipe enables them.
   - `extension-release` carries `ID=keel`, `SYSEXT_LEVEL`, `SYSEXT_ID`, `SYSEXT_VERSION_ID` and `ARCHITECTURE`. The match key is `SYSEXT_LEVEL` (26.08 style, set in the host `os-release` by the image), not `VERSION_ID` (ADR 0005). `ujust` refuses a mismatch.
   - Must coexist with Podman. Docker, k3s and kubeadm should coexist with each other. If not, document the limit and warn in the `ujust` recipe.
   - Kubernetes sysexts need swap off. Keel ships no zram by default.
6. Add install and remove recipes with `add-ujust-recipe`.
7. CI (planned, #21): build, boot a VM, merge and unmerge, check a mismatched level is refused, publish to Releases. Release tag `sysext-<level>`, assets `<extension>-<level>-<arch>.raw` and `<same>.raw.sha256` (for example `keel-docker-26.08-x86_64.raw`), published with `--latest=false`.
8. Update `docs/sysexts.md` and `CHANGELOG.md` (see `update-docs`).
9. Run `shellcheck` on scripts. Open a PR against `testing` with `Refs #N`. Do not merge.
