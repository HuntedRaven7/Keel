# 0009. x86_64-v3 baseline, uutils and sudo-rs stay

- Status: Accepted
- Issue: #3

## Context

Keel builds on Dakota ([ADR 0001](0001-base-is-dakota-via-buildstream.md)), which requires x86_64-v3 and ships uutils-coreutils and sudo-rs.

## Decision

Inherit Dakota's x86_64-v3 requirement. Keep Dakota's uutils-coreutils and sudo-rs. Revisit only on a concrete failure.

## Consequences

CPUs without x86_64-v3 are unsupported. Keel does not carry its own coreutils or sudo build.
