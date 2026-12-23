# 0007. Installer tooling

- Status: Accepted
- Issue: #10

## Context

Keel needs an installer ISO that creates the first user on a bootc image. Earlier work considered Butterknife (GPL-2.0, Debian/debootstrap, no bootc support) and image-builder `generic-iso`.

## Decision

Use the standalone [HuntedRaven7/debknife](https://github.com/HuntedRaven7/debknife): a Debian 13 live ISO, Apache-2.0, supporting bootc/composefs and ostree, with a TUI and an unattended preseed. debknife creates the first user with `bootc install mount --sysroot ... --latest` before `bootc install finalize`. Keel ships no installer code, no first-user service, and no qcow2/ISO build scripts.

## Consequences

CI VM tests pin a debknife commit and generate an unattended preseed. Installer issues and PRs live in the debknife repo; Keel issue #10 is closed/superseded.
