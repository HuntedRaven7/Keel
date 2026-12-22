# 0008. Sysext signing

- Status: Accepted-for-later
- Issue: #33

## Context

Users download sysexts from GitHub Releases and merge them into the host. They need a way to check them.

## Decision

- The first stable release ships a sha256 file per sysext and the `SYSEXT_LEVEL` check ([ADR 0005](0005-sysext-host-version-matching.md)).
- Later: keyless cosign signing of the checksum manifest, plus optional dm-verity signing with a trust certificate committed to the image in `/usr/lib/verity.d/`.
- Rejected: Dakota's disposable-key scheme. Users would have to trust a new certificate on every update.

## Consequences

The first stable has integrity checks but no signature on sysexts. Signing is tracked in #33.
