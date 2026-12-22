# Keel

The backbone of your homelab.

> **Status:** early, under construction. Nothing here is released or usable yet. Progress is tracked in the epic [#14](https://github.com/HuntedRaven7/Keel/issues/14).

Keel is a headless homelab server image. It is a [bootc](https://containers.github.io/bootc/) image built from the Dakota base with BuildStream, published as `ghcr.io/huntedraven7/keel`.

## Goals

- A headless server that is as simple as Ubuntu to install, use and update.
- Atomic, image-based updates through bootc.
- Docker, Kubernetes, Tailscale and NetBird shipped as systemd sysexts, not baked into the base image.
- A separate NVIDIA image for GPU hosts.
- `testing` and `stable` streams, with changes promoted from `testing` to `stable`.
- Common tasks exposed as `ujust` recipes.

All goals above are planned, not implemented.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities as described in [SECURITY.md](SECURITY.md).

## License

Apache-2.0. See [LICENSE](LICENSE).
