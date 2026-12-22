# 0004. Testing and stable branch model

- Status: Accepted
- Issue: #2, #4

## Context

Users need a stable channel, and changes need a place to soak.

## Decision

Follow Dakota. `testing` builds `:testing` and timestamped `:testing-YYYYMMDD` tags, and older testing images are kept. `stable` builds `:stable` and dated stable tags. Stable is promoted by a PR from `testing` to `stable`, gated on a passing VM boot smoke test. PR builds do not push. No automatic rollback.

## Consequences

The default branch `main` must be renamed to `testing` (repo-admin action, #2). Until then PRs target `main`.
