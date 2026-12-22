# 0007. Installer tooling

- Status: Proposed (needs research)
- Issue: #10

## Context

Keel needs an installer ISO that creates the first user, plus a qcow2 for CI tests.

## Options (from #10)

- Butterknife (https://justaguy.dev/drew/butterknife), preferred if it supports bootc and BuildStream-built images and a user-creation flow.
- `bootc-image-builder` as the fallback.

Other settings: XFS default filesystem, Btrfs optional. CI boots a VM (QEMU/KVM) and checks SSH.

## Decision

None yet.
