# CI

Status: only `docs-check.yml` is **implemented**. The rest is **planned** (#4, #21).

## Implemented

- `docs-check.yml`: on pull requests, emits a `::warning::` when files outside `docs/` and `CHANGELOG.md` change and neither `docs/` nor `CHANGELOG.md` changed. It never fails.

## Planned

- Runners: GitHub-hosted. The label `ubuntu-26.04` is unverified. Use `ubuntu-24.04` if it does not exist.
- Build cache: `tuna-os/bst-ci` `multirunner-build.yml`, pinned by commit SHA. Inputs include `image_name`, `bst_target`, `num_chunks`, `core_split`, `plan_from_remotes`. Export, sign and push (`build_final`) stay in this repo.
- Shared actions: `projectbluefin/actions` at `@v1`, Renovate-managed. Candidates: `setup-runner`, `preflight`, `detect-changes`, `validate-pr`, `generate-tags`, `push-image`, `create-manifest`, `sign-and-publish`, `scan-image`, `chunka` or `rechunk`, `generate-release-notes`, `create-release`, `ghcr-cleanup`, `validate-pr-title`.
- Signing: keyless cosign, SBOM, SLSA provenance.
- Tags: `testing` builds `:testing` and `:testing-YYYYMMDD`, older testing images kept. `stable` publishes `:stable` as a copy of the tested `:testing` digest, plus dated stable tags and a stable Release.
- Pull request builds do not push.
- No automatic rollback.
- Sysext CI: see [sysexts.md](sysexts.md). Sysext assets are published to tag `sysext-<level>` with `--latest=false` ([ADR 0005](adr/0005-sysext-host-version-matching.md)).

Pipeline workflows are developed on another branch: (in PR #30), ci-pipeline.md. Base image build: (in PR #27), base-image.md.

## Conventions

Pin actions by full SHA with a version comment. Minimal `permissions`. Run `shellcheck` on scripts.
