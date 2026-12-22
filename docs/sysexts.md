# Sysexts

Status: **planned** (epic #6). No sysext is built yet.

Docker, Kubernetes, Tailscale and NetBird (`keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`) are systemd system extensions, kept out of the main image and published to GitHub Releases ([ADR 0002](adr/0002-sysexts-outside-image-on-github-releases.md)). Users install them with `ujust` (#11).

## Planned sysexts

| Sysext | Contents | Issue |
|---|---|---|
| `keel-docker` (Docker CE) | Static Docker CE, Compose, Buildx. Units disabled by preset. Enable adds the user to `docker` | #15 |
| Rootless Docker | `dockerd-rootless-setuptool.sh`, rootlesskit, slirp4netns or pasta, subuid/subgid, user unit | #16 |
| `keel-k3s` | k3s and kubectl. Ships its own containerd | #17 |
| `keel-kubeadm` | kubeadm, kubelet, kubectl. Ships its own containerd | #18 |
| `keel-tailscale` | `tailscaled`, `tailscale` | #19 |
| `keel-netbird` | NetBird, reusing Dakota's `netbird.service` where possible | #20 |

## Rules

- Units are disabled by preset. The `ujust` recipe enables them.
- Docker must run alongside Podman.
- Kubernetes sysexts should coexist with Docker and each other. If they cannot, document the limits and warn in the recipe.
- k3s and kubelet need swap off. Keel ships no zram by default.
- Naming: elements are `elements/sysext/keel-*.bst` (planned). The `extension:` variable equals the name, so `extension-release.keel-*` matches the image filename, as systemd-sysext requires.
- Each sysext carries `ID=keel`, `SYSEXT_LEVEL`, `SYSEXT_ID`, `SYSEXT_VERSION_ID` and `ARCHITECTURE`. The host `os-release` carries `SYSEXT_LEVEL` (26.08 style), set by the image. A mismatch is refused by `ujust` ([ADR 0005](adr/0005-sysext-host-version-matching.md)).
- Release tag `sysext-<level>`. Assets `<extension>-<level>-<arch>.raw` and `<same>.raw.sha256`, for example `keel-docker-26.08-x86_64.raw`. Published with `--latest=false`.
- Signing: sha256 and `SYSEXT_LEVEL` at first stable, cosign and dm-verity later ([ADR 0008](adr/0008-sysext-signing.md), #33).

## Update mechanism (undecided, #5)

Options: the mechanism from Dakota PR #2206, or `frostyard/updex`, wrapped by a `ujust` script. Hosting is GitHub Releases.

## Implementation status

Still **planned** on this branch. Work in progress on other branches: build tooling and Docker, Tailscale, NetBird (in PR #29, docs in sysexts-build.md), k3s and kubeadm (in PR #28, docs in sysexts-kubernetes.md), `ujust` recipes (in PR #25, docs in ujust.md), pipelines (in PR #30, docs in ci-pipeline.md).

## CI (planned, #21)

Build each sysext, boot a VM, merge and unmerge, check a mismatched level is refused, publish to Releases.

## Reference

projectbluefin/dakota#2206, Dakota `docker.bst`, `files/docker/`, `files/sysext-catalog/`.
