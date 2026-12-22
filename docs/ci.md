# CI

Status: only `docs-check.yml` is **implemented**. The rest is **planned** (#4, #21).

## Implemented

- `docs-check.yml`: on pull requests, emits a `::warning::` when files outside `docs/` and `CHANGELOG.md` change and neither `docs/` nor `CHANGELOG.md` changed. It never fails.

## Planned

- Runners: GitHub-hosted. The label `ubuntu-26.04` is unverified. Use `ubuntu-24.04` if it does not exist.
- Build cache: `tuna-os/bst-ci` `multirunner-build.yml`, pinned by commit SHA. Inputs include `image_name`, `bst_target`, `num_chunks`, `core_split`, `plan_from_remotes`. Export, sign and push (`build_final`) stay in this repo.
- Shared actions: `projectbluefin/actions` at `@v1`, Renovate-managed. Candidates: `setup-runner`, `preflight`, `detect-changes`, `validate-pr`, `generate-tags`, `push-image`, `create-manifest`, `sign-and-publish`, `scan-image`, `chunka` or `rechunk`, `generate-release-notes`, `create-release`, `ghcr-cleanup`, `validate-pr-title`.
- Signing: keyless cosign, SBOM, SLSA provenance.
- Tags: `testing` builds `:testing` and `:testing-YYYYMMDD`, older testing images kept. `stable` builds `:stable` and dated stable tags.
- Pull request builds do not push.
- No automatic rollback.
- Sysext CI: see [sysexts.md](sysexts.md).

## Conventions

Pin actions by full SHA with a version comment. Minimal `permissions`. Run `shellcheck` on scripts.
