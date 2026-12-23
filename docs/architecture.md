# Architecture

Keel is a headless homelab server image, as simple as Ubuntu. Everything here is **planned** unless marked otherwise. Nothing but docs and `docs-check` is implemented yet. Epic: #14.

## Layers

1. **Base (planned, #3):** Dakota (projectbluefin/dakota) built from source with BuildStream and freedesktop-sdk elements, through a junction pinned at a green commit. Headless only. x86_64 (v3 baseline, [ADR 0009](adr/0009-x86-64-v3-and-uutils-sudo-rs.md)); aarch64 later (#35). See [ADR 0001](adr/0001-base-is-dakota-via-buildstream.md).
2. **Rechunk and post-process (planned, #3):** a Containerfile rechunks the BuildStream output so updates are OTA deltas. Output: OCI image `ghcr.io/huntedraven7/keel`.
3. **Sysexts (planned, #6):** `keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`, installed on demand. See [sysexts.md](sysexts.md).
4. **NVIDIA variant (planned, #7):** separate image `ghcr.io/huntedraven7/keel-nvidia`. See [ADR 0003](adr/0003-nvidia-is-a-separate-image.md).

## Planned system defaults

| Area | Decision | Issue |
|---|---|---|
| Updates | `uupd`, no automatic reboot by default. Firmware updates notify only | #5 |
| Network | NetworkManager, systemd-resolved with mDNS, nftables (SSH open), SSH on | #9 |
| Hardware | Lid and sleep ignored, no zram, Wi-Fi yes, Bluetooth no | #8 |
| Userland | Bash, common server tools, Podman, no Distrobox, Homebrew via `ujust brew` | #12 |
| Commands | `ujust` recipes based on projectbluefin/common | #11 |
| Install | debknife standalone live ISO; no installer in the image | #10 |

Related docs on other branches: base-image.md (in PR #27), network.md and hardware.md (in PR #24).

## Open decisions

- Sysext and host version matching is decided: [ADR 0005](adr/0005-sysext-host-version-matching.md) (#5). Signing: [ADR 0008](adr/0008-sysext-signing.md) (#33)
- ZFS kernel strategy: [ADR 0006](adr/0006-zfs-kernel-strategy.md) (#8)
- Install: debknife standalone live ISO ([ADR 0007](adr/0007-installer-tooling.md), #10); no installer in the image.
