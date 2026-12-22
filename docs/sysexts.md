# Sysexts

Status: **planned** (epic #6). No sysext is built yet.

Docker, Kubernetes, Tailscale and NetBird are systemd system extensions, kept out of the main image and published to GitHub Releases ([ADR 0002](adr/0002-sysexts-outside-image-on-github-releases.md)). Users install them with `ujust` (#11).

## Planned sysexts

| Sysext | Contents | Issue |
|---|---|---|
| Docker CE | Static Docker CE, Compose, Buildx. Units disabled by preset. Enable adds the user to `docker` | #15 |
| Rootless Docker | `dockerd-rootless-setuptool.sh`, rootlesskit, slirp4netns or pasta, subuid/subgid, user unit | #16 |
| k3s | k3s and kubectl. Ships its own containerd | #17 |
| kubeadm | kubeadm, kubelet, kubectl. Runtime (containerd or Docker CRI) undecided | #18 |
| Tailscale | `tailscaled`, `tailscale` | #19 |
| NetBird | NetBird, reusing Dakota's `netbird.service` where possible | #20 |

## Rules

- Units are disabled by preset. The `ujust` recipe enables them.
- Docker must run alongside Podman.
- Kubernetes sysexts should coexist with Docker and each other. If they cannot, document the limits and warn in the recipe.
- k3s and kubelet need swap off. Keel ships no zram by default.
- Each sysext carries release metadata for matching against the host. The mechanism is undecided: [ADR 0005](adr/0005-sysext-host-version-matching.md).

## Update mechanism (undecided, #5)

Options: the mechanism from Dakota PR #2206, or `frostyard/updex`, wrapped by a `ujust` script. Hosting is GitHub Releases.

## CI (planned, #21)

Build each sysext, boot a VM, merge and unmerge, check a mismatched level is refused, publish to Releases.

## Reference

projectbluefin/dakota#2206, Dakota `docker.bst`, `files/docker/`, `files/sysext-catalog/`.
