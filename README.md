# Keel

The backbone of your homelab.

> **Status:** early, under construction. Nothing here is released or usable yet. Progress is tracked in the epic [#14](https://github.com/HuntedRaven7/Keel/issues/14).

Keel is a headless homelab server image. It is a [bootc](https://containers.github.io/bootc/) image built from the Dakota base with BuildStream, published as `ghcr.io/huntedraven7/keel`.

## Requirements

- x86_64 only for now. aarch64 is planned.
- The CPU must support x86_64-v3 (Intel Haswell, 2013, or newer, and equivalent AMD). This is inherited from Dakota.

## Goals

- A headless server that is as simple as Ubuntu to install, use and update.
- Atomic, image-based updates through bootc.
- Docker, Kubernetes, Tailscale and NetBird shipped as systemd sysexts, not baked into the base image. Sysext names use the `keel-` prefix: `keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`.
- A separate NVIDIA image for GPU hosts.
- `testing` and `stable` streams. Pull requests target `testing`, and `stable` is promoted by a PR from `testing`.
- Common tasks exposed as `ujust` recipes: `docker`, `kubernetes`, `tailscale`, `netbird`, `brew`, `update` and `open-port`. These are planned or in review.

All goals above are planned, not implemented.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities as described in [SECURITY.md](SECURITY.md).

## License

Apache-2.0. See [LICENSE](LICENSE).
