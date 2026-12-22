# 0001. Base is Dakota via BuildStream

- Status: Accepted
- Issue: #3

## Context

Keel needs a bootc base for a headless server.

## Decision

Use Dakota (projectbluefin/dakota), built from source with freedesktop-sdk elements through BuildStream. Pin the Dakota junction at a green commit (see tuna-os/bst-image-template). Headless only, no desktop elements. x86_64 and aarch64. A Containerfile does rechunk and post-process only, because rechunking is required for OTA deltas.

## Consequences

Builds need BuildStream caching (#4). What to junction and what to override is still open and tracked in #3.
