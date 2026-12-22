# 0004. Testing and stable branch model

- Status: Accepted
- Issue: #2, #4

## Context

Users need a stable channel, and changes need a place to soak.

## Decision

Follow Dakota. `testing` builds `:testing` and timestamped `:testing-YYYYMMDD` tags, and older testing images are kept. `stable` publishes `:stable` and dated stable tags. `:stable` is a copy of the tested `:testing` digest, not a rebuild: it is the same signed, smoke-tested image, and cosign signatures are digest-scoped, so they stay valid. A stable GitHub Release is still created. Stable is promoted by a PR from `testing` to `stable`, gated on a passing VM boot smoke test. PR builds do not push. No automatic rollback.

## Consequences

The owner renamed the default branch `main` to `testing`, and `stable` exists (#2). PRs target `testing`. `stable` changes only through a promotion PR.

Because `:stable` is a copy, what users get on stable is byte-identical to what was tested. Dated stable tags and the stable Release record each promotion.
