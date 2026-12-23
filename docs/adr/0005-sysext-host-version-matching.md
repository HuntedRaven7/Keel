# 0005. Sysext and host version matching

- Status: Accepted
- Issue: #5

## Context

A sysext must not merge onto a host it was not built for. `VERSION_ID` in `os-release` changes on every OS update, so matching on it would break sysexts on each update.

## Decision

- The match key is `SYSEXT_LEVEL` in the host `os-release` (26.08 style). The image sets it. It is not `VERSION_ID`.
- Each extension-release file carries `ID=keel`, `SYSEXT_LEVEL`, `SYSEXT_ID`, `SYSEXT_VERSION_ID` and `ARCHITECTURE`.
- A mismatch is refused by `ujust`, and CI tests that it is refused (#21).
- Sysexts are published to GitHub Releases under the tag `sysext-<level>`.
- The asset name is `<extension>-<level>-<arch>.raw`, where `<extension>` already carries the `keel-` prefix, for example `keel-docker-26.08-x86_64.raw`. Its checksum file is `<same>.raw.sha256`.
- Releases are published with `--latest=false`.

## Consequences

Sysexts keep working across OS updates within a level. A new level needs new sysext builds. Signing is covered in [ADR 0008](0008-sysext-signing.md). The update tool choice is still tracked in #5.
