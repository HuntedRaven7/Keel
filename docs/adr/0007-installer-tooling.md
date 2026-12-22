# 0007. Installer tooling

- Status: Proposed (needs research)
- Issue: #10

## Context

Keel needs an installer ISO that creates the first user, plus a qcow2 for CI tests.

## Options (from #10)

- Butterknife (https://justaguy.dev/drew/butterknife). Ruled out, see below.
- `bootc install to-disk` with image-builder `generic-iso`.
- `bootc-image-builder` as a fallback.

Other settings: XFS default filesystem, Btrfs optional. CI boots a VM (QEMU/KVM) and checks SSH.

## What is known

- Butterknife is GPL-2.0 and based on Debian/debootstrap. It cannot install bootc images.
- Keel's installer is an original implementation using `bootc install to-disk` and image-builder `generic-iso`.

## Decision

Stays Proposed until the first real ISO build (#36).
