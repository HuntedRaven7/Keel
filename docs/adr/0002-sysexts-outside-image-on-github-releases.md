# 0002. Sysexts live outside the image, on GitHub Releases

- Status: Accepted
- Issue: #6

## Context

Docker, Kubernetes, Tailscale and NetBird are not needed on every server, and they update faster than the OS.

## Decision

Ship them as systemd sysexts, not in the main image. Publish them to GitHub Releases. Units are disabled by preset and enabled by `ujust` recipes.

## Consequences

The main image stays small. Sysext and host versions must be matched, which is decided in [ADR 0005](0005-sysext-host-version-matching.md) (Accepted). The sysext update tool is also undecided (#5).
