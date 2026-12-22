# CI pipeline

Implements issues #4 (CI, caching, signing, promotion) and #21 (sysext CI skeleton). It stacks on PR #27 (base image) and uses its `Justfile` recipes. Nothing here has run on GitHub yet. See [What is verified](#what-is-verified).

## Workflows

| Workflow | Trigger | What it does |
|---|---|---|
| `build.yml` | push to `testing` or `stable`, pull request, dispatch | Builds `oci/keel.bst`, rechunks, pushes, signs, scans. Stable also creates a GitHub Release. |
| `promote.yml` | dispatch, optional weekly schedule | Opens or refreshes the `testing` to `stable` PR and posts the release gate. |
| `smoke-test.yml` | called by `promote.yml`, dispatch | Installs the image into a qcow2, boots it in QEMU/KVM, logs in over SSH. |
| `release.yml` | called by `build.yml` on stable, dispatch | Creates the GitHub Release `stable-YYYYMMDD(.N)` with SBOM diff and verification notes. |
| `sysext.yml` | push or PR touching sysext files, dispatch | Builds, VM-tests and publishes sysexts (#21). |
| `cleanup.yml` | monthly, dispatch | Prunes old GHCR images by a conservative rule. |
| `ci-lint.yml` | PR or push touching CI files | actionlint, SHA pins, shellcheck, tests of `scripts/ci`, pinned-fetches gate. |

Existing `pr-title.yml`, `docs-check.yml`, `lint-ujust.yml` and `lint-installer.yml` (other PRs) are not changed.

## Job graph of `build.yml`

```
changes ──► multirunner (tuna-os/bst-ci: plan, core, chunks, element cache)
                │
                ▼
           build_final   export ► chunkify (chunkah) ► bootc lint ► push-image
                │
        ┌───────┼───────────┐
        ▼       ▼           ▼
      sign    scan      (stable only) release ◄── sign
   (cosign,  (Trivy)
 SBOM, SLSA)
                                   build-gate: one always-running check "build"
```

- `changes` runs `scripts/ci/changed.sh`. A pull request or a push to `testing` builds only when a build input changed (`elements/`, `files/`, `installer/`, `include/`, `project.conf`, `Justfile`, `Containerfile`, `buildstream-ci.conf`, `build.yml`). A push to `stable` always builds. A dispatch always builds.
- `multirunner` calls `tuna-os/bst-ci/.github/workflows/multirunner-build.yml` at a commit SHA. It plans only the elements that no public cache (cache.projectbluefin.io, GNOME, freedesktop-sdk) has, builds them across runners and hands the BuildStream cache to `build_final` as archives and per-element artifacts on GHCR (`ghcr.io/huntedraven7/keel/cache-keel-*`, `bst-cache-keel`).
- `build_final` stays in this repo, so the signing identity is this repository. It runs the recipes of PR #27: `just bst build`, `just export`, `just chunkify` (chunkah, via bst-ci's `chunkify.sh`), `just lint`. It pushes with `bootc-build/push-image`.
- Rechunking uses the Justfile's `chunkify`, not the `bootc-build/chunka` action. chunkah needs the ownership manifest that the BuildStream build writes, and the Justfile already wires that up.
- Pull requests build and lint the image and never push, sign or scan. Pull requests from forks are not built (the build needs `packages: write`).
- `build-gate` is the job to require in branch protection. It passes when every other job passed or was skipped.

## Tags

| Branch | Tags pushed |
|---|---|
| `testing` | `:testing`, `:testing-YYYYMMDD`, or `:testing-YYYYMMDD.N` when that day's tag exists |
| `stable` | `:stable`, `:stable-YYYYMMDD`, or `:stable-YYYYMMDD.N` |

`scripts/ci/tags.sh` computes them from the tags already in GHCR (N is the highest existing suffix plus one). A dated tag is never moved. Both tags point at one digest: the default tag is pushed and the dated tag is a server-side copy. The same version string (`YYYYMMDD` or `YYYYMMDD.N`) goes into `/usr/lib/os-release` (`VERSION_ID`) and the `org.opencontainers.image.version` label through `OCI_IMAGE_VERSION`.

The Bluefin `generate-tags` action is not used. It builds Fedora style `testing-<ver>` tags, and renames the stable stream to `stable-daily`.

## Signing, SBOM, provenance, scan

`sign` calls `bootc-build/sign-and-publish` with `signing-mode: keyless`:

- a cosign signature in the legacy `sha256-<digest>.sig` layout that podman and `bootc switch` read (`new-bundle-format: false`);
- an SPDX SBOM from Syft, attached with ORAS and signed;
- a GitHub SBOM attestation and SLSA build provenance (`actions/attest-build-provenance`).

The job fails when the image was not signed. SBOM and attestation steps retry and do not fail the run alone.

Verify an image:

```sh
cosign verify ghcr.io/huntedraven7/keel:stable \
  --certificate-identity-regexp '^https://github\.com/HuntedRaven7/Keel/\.github/workflows/build\.yml@refs/heads/(testing|stable)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify oci://ghcr.io/huntedraven7/keel:stable --repo HuntedRaven7/Keel
```

`scan` runs `bootc-build/scan-image` (Trivy) on the pushed digest and uploads SARIF to the Security tab. It reports and does not block: the action ignores `exit-code`. The scan runs after the push, not before, because the image is several GB and a pre-push scan needs an archive of it on a nearly full runner disk.

## Promotion: testing to stable

Follows ADR 0004 and Dakota. Nobody pushes to `stable`.

1. Run `promote.yml` (`gh workflow run promote.yml --ref testing`), or set the repository variable `KEEL_PROMOTE_SCHEDULE` to `true` to refresh the PR every Tuesday 06:00 UTC.
2. `prepare` compares the trees of `testing` and `stable`. When they are equal, or one branch does not exist yet, it ends with a notice. Otherwise it reads `:testing` from GHCR and checks two things: the `org.opencontainers.image.revision` label equals the tip of `testing`, and `cosign verify` accepts the digest.
3. `smoke` calls `smoke-test.yml` on that digest (only when the signature verified).
4. `promote` rebuilds the branch `auto/promote-testing-to-stable` as one commit on top of `stable` that carries the tree of `testing` (`scripts/ci/promote-branch.sh`, the method of `reusable-promote-squash.yml`), opens or edits the PR, renders its body with `render-pr-body`, fills the gate checklist with `render-gate-section`, and posts the commit status `keel/promotion-gate` on the branch.

The status is `success` only when the image is current, verified and the smoke test passed. It is `failure` when the smoke test failed or the signature did not verify, and `pending` otherwise. Make it a required status on `stable`. A merge of the PR starts `build.yml` on `stable`, which builds, signs and releases `:stable`.

The smoke test skips while `installer/build.sh` and `tests/installer/smoke-qcow2.sh` (PR #26) are not in the checkout. A skip ends the run green and leaves the gate `pending`, so nothing is promoted without a boot test.

There is no automatic rollback. To roll back, revert on `testing` through a PR and promote again. Do not move `:stable` by hand.

The promotion branch is pushed with `GITHUB_TOKEN`, so GitHub starts no workflows for it. Checks that run on pull requests (title lint) will not appear on the promotion PR. Either require only `keel/promotion-gate` there, or close and reopen the PR to start them.

## Releases

`release.yml` runs after a signed stable push. It calls `bootc-build/create-release` with the SBOM of that run (`sbom-keel` artifact), the dated stable tag as release tag, and the image digest. To redo one: `gh workflow run release.yml -f tag=stable-20260514 -f run_id=<build run id>`. `generate-release-notes` (git-cliff) is not used: it accepts only `v1.2.3` tags and needs a `cliff.toml`.

`create-release` diffs against the previous release it finds. Sysext releases (`sysext-<level>`) are created with `--latest=false`, and have no SBOM asset, so the diff step logs a warning and skips when it meets one.

## Sysext pipeline (#21)

`scripts/ci/sysexts.json` lists the sysexts: `keel-docker`, `keel-tailscale`, `keel-netbird`, `keel-k3s`, `keel-kubernetes`. Each has an `element` path below `elements/`. The sysext branches (`feat/sysext-core`, `feat/sysext-kubernetes`) own the elements. The paths in the file (`sysext/<name>.bst`) are a guess to be corrected by them. An entry whose element file is missing is skipped, so this workflow can merge first.

Element contract: `bst artifact checkout` yields either one `*.raw` image or a root file system. Both need `usr/lib/extension-release.d/extension-release.<name>` with `SYSEXT_LEVEL` (and `ARCHITECTURE`, when present, equal to the job's arch). A root file system is packed as squashfs with zstd and files owned by root.

| Job | What |
|---|---|
| `matrix` | `sysext-matrix.sh` expands the file to name and arch jobs. |
| `build` | `just bst build` and checkout, then `sysext-pack.sh` writes `<name>-<level>-<arch>.raw` and `.sha256` (`<hex>  <file>`). The level comes from the extension-release file. |
| `vm-test` | x86_64 only. `sysext-vm-test.sh` boots the Keel qcow2 of the branch image, merges and unmerges the sysext, sets the host `SYSEXT_LEVEL` to another value and checks that the merge then refuses the sysext. When `files/just/lib/keel-common.sh` (PR #25) exists, it also runs that file's `check_level` for the right and wrong level. |
| `publish` | `sysext-publish.sh` uploads to the release `sysext-<level>` (created on demand, not marked latest). Assets of the same name are replaced. |

This matches the layout that PR #25 assumes: tag `sysext-<level>`, asset `<name>-<level>-<arch>.raw`, checksum file `<asset>.sha256`.

Publishing happens on a push to `stable`, or on a dispatch with `publish` ticked on `testing` or `stable`. Pull requests and other pushes build and test only. It refuses to publish while the VM test cannot run (installer missing), unless the repository variable `KEEL_SYSEXT_PUBLISH_UNTESTED` is `true`. aarch64 sysexts are built and published but not booted: hosted arm64 runners are not assumed to offer KVM.

Open: PR #25's `keel-common.sh` uses the names `docker`, `k3s`, `kubeadm`, `tailscale`, `netbird`. The names here follow the request: `keel-docker`, `keel-k3s`, `keel-kubernetes` and so on. One side has to change before `ujust` can download these assets.

## Retention

`cleanup.yml` calls `bootc-build/ghcr-cleanup` on the package `keel`. The rule keeps older timestamped images:

- never deletes `:testing`, `:stable` or `:stable-*`;
- deletes a tagged image only when it is older than 365 days and not among the 90 newest tagged images;
- deletes an untagged image (signature, SBOM and attestation artifacts included, once their image is gone) only after 365 days, keeping at least 10.

The action applies one age to everything, so untagged images also live for a year. That costs little storage and avoids deleting the signatures of a live image. It runs monthly as a dry run. Set the repository variable `KEEL_CLEANUP_LIVE` to `true` to delete for real, after reading one dry run. A manual dispatch has its own `dry_run` box. The bst-ci cache packages are not touched.

## Runner

Request: Ubuntu 26.04. The label `ubuntu-26.04` (x64) and `ubuntu-26.04-arm` are valid GitHub-hosted labels. Sources, checked while writing this page:

- GitHub docs, "GitHub-hosted runners" (docs.github.com/en/actions/reference/runners/github-hosted-runners), standard runners table lists both labels;
- `actions/runner-images` README, which lists `ubuntu-latest` or `ubuntu-26.04`, with the image release `ubuntu26/20261214.36`;
- `projectbluefin/dakota` runs its build on `ubuntu-26.04`, and `bootc-build/setup-runner` supports it (podman 5, no upgrade needed).

Every job uses `${{ vars.KEEL_RUNNER || 'ubuntu-26.04' }}`. If something breaks on 26.04, set the repository variable `KEEL_RUNNER` to `ubuntu-24.04` and `KEEL_RUNNER_ARM` to `ubuntu-24.04-arm`. The `multirunner` job gets the same value through its `runner_label` input. `setup-runner` upgrades podman on 24.04.

## Pins and Renovate

Every `uses:` is a full commit SHA with a version comment. `scripts/ci/check-pins.sh` fails otherwise (run by `ci-lint.yml`).

| What | Pin | Where |
|---|---|---|
| `projectbluefin/actions` | `9a8faac56515bf8a528472724b3de07724c36959` (`v1`) | many `uses:` lines |
| `tuna-os/bst-ci` | `2daee3ba91e6bbbd274fe3ceaeb028011b9d8e14` | `build.yml` `uses:` and `BST_CI_COMMIT`, Justfile `bst_ci_commit` |
| bst2 container | digest `sha256:ca6001c4...5196cc` | `build.yml`, `sysext.yml`, Justfile |

The bst-ci pin is the one in the Justfile and in `tuna-os/bst-image-template`, so the multirunner and `chunkify.sh` come from the same commit. `check-pins.sh` fails when the three copies differ. bst-ci has newer commits (latest checked: `2daee3ba91e6bbbd274fe3ceaeb028011b9d8e14`). Move all three copies in one commit.

Renovate is app-managed and unchanged. Its `github-actions` manager bumps the SHA pins that have a version comment, including the reusable workflow `uses:` lines. The `BST_CI_COMMIT` env value, the Justfile `bst_ci_commit` and the bst2 digests are not `uses:` lines. Bumping them needs a custom regex manager in `renovate.json`. That config is not added here; `check-pins.sh` makes a partial bump fail in CI instead.

## Secrets and permissions

No secrets besides the automatic `GITHUB_TOKEN`. Signing is keyless (OIDC).

Workflows default to `permissions: {}`. Per job:

| Job | Permissions |
|---|---|
| `changes`, `matrix`, `ci-lint` | `contents: read` |
| `multirunner` | `contents: read`, `packages: write` (cache archives) |
| `build_final` | `contents: read`, `packages: write` |
| `sign` | `contents: read`, `packages: write`, `id-token: write`, `attestations: write` |
| `scan` | `contents: read`, `packages: read`, `actions: read`, `security-events: write` |
| `release` | `contents: write`, `actions: read`, `packages: read` |
| `promote` | `contents: write`, `pull-requests: write`, `statuses: write` |
| `smoke`, `vm-test` | `contents: read`, `packages: read` |
| sysext `build` | `contents: read` |
| sysext `publish` | `contents: write` |
| `cleanup` | `packages: write` |

Optional repository variables: `KEEL_RUNNER`, `KEEL_RUNNER_ARM`, `KEEL_PROMOTE_SCHEDULE`, `KEEL_CLEANUP_LIVE`, `KEEL_SYSEXT_PUBLISH_UNTESTED`.

## Repository settings the owner must change

These need admin rights. Nothing in this PR changes them.

1. Rename the default branch `main` to `testing`, then create `stable` from it (issue #2). The workflows trigger on those two names.
2. Branch protection or rulesets:
   - `testing`: require a pull request, require the checks `build` (from `build.yml`), `lint` (from `ci-lint.yml`) and the PR title check, block force pushes and deletion.
   - `stable`: require a pull request, require the status `keel/promotion-gate`, block force pushes and deletion, allow no direct pushes. Do not enable "require branches to be up to date" if it blocks the promotion branch, which is rebuilt on `stable`.
3. Settings, Actions, General: set "Workflow permissions" to read-only, and tick "Allow GitHub Actions to create and approve pull requests" (`promote.yml` opens the PR).
4. GHCR package `keel`: after the first push, set visibility to Public (installed systems pull without credentials; `build_final` warns while it is private). Link it to the repository and keep the repository's access at Write, under Package settings, "Manage Actions access". If the package exists already from a manual push, add the repository there, or `GITHUB_TOKEN` pushes fail.
5. Security: enable code scanning if the repository is private and `scan` should upload SARIF. Public repositories have it.
6. Optional: set the repository variables above.

## How to rerun

| Need | Command |
|---|---|
| Rebuild a branch | `gh workflow run build.yml --ref testing` (or `stable`). Add `-f push_image=false` for a build without a push. |
| Re-run failed jobs | `gh run rerun <run id> --failed`. `build_final` computes the tags again, so a re-run after a successful push gets the next `.N` tag. |
| Open or refresh the promotion PR | `gh workflow run promote.yml --ref testing` |
| Redo a stable release | `gh workflow run release.yml -f tag=stable-YYYYMMDD -f run_id=<build run id>` |
| One sysext, published | `gh workflow run sysext.yml --ref stable -f only=keel-docker -f publish=true` |
| Smoke test an image | `gh workflow run smoke-test.yml -f image=ghcr.io/huntedraven7/keel:testing` |
| Prune images, dry run | `gh workflow run cleanup.yml` |
| Run the script tests locally | `scripts/ci/test-*.sh` and `scripts/ci/check-pins.sh` |

## What is verified

Checked on a workstation: `actionlint` 1.7.12 passes on every workflow; every file parses as YAML and `sysexts.json` as JSON; shellcheck passes on `scripts/ci/*.sh`; the script tests pass (tags, change detection, promotion branch rebuild against a scratch repository, sysext matrix, packing into squashfs, publishing against a stub `gh`); every `uses:` SHA resolves through the GitHub API and the version comment points at it; every `with:` key exists in the pinned `action.yml` or reusable workflow, and no required input is missing.

Not run, because it needs GitHub or hardware: any workflow run; the bst-ci multirunner on `ubuntu-26.04` (bst-ci defaults to 24.04); `just export` and `just chunkify` on a hosted runner; keyless signing, attestations and the `.sig` assertion; Trivy upload; `promote.yml` PR creation and `render-*` output; `create-release`; `ghcr-cleanup`; the VM tests (they need PR #25, PR #26, the sysext elements and a pushed `:testing` image); the aarch64 jobs.

Known gaps:

- The image is built for x86_64 only. aarch64 needs a second `multirunner` call with `arch: aarch64`, a build job on `ubuntu-26.04-arm`, arch-suffixed tags and `bootc-build/create-manifest`. Not done here.
- The sysext element paths in `sysexts.json` are assumptions.
- The `:stable` build compiles from the cache again instead of copying the tested `:testing` digest, as ADR 0004 says. Dakota copies the digest. That would make `:stable` the exact tested image, and is worth a later ADR.
