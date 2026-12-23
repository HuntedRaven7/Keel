# CI pipeline

Implements issues #4 (CI, caching, signing, promotion) and #21 (sysext CI skeleton). It stacks on PR #27 (base image) and uses its `Justfile` recipes. Nothing here has run on GitHub yet. See [What is verified](#what-is-verified).

## Workflows

| Workflow | Trigger | What it does |
|---|---|---|
| `build.yml` | push to `testing` or `stable`, pull request, dispatch | On `testing` and pull requests: builds `oci/keel.bst`, rechunks, pushes (testing only), signs, scans. On `stable`: no build; copies the tested `:testing` digest to `:stable` and creates a GitHub Release. |
| `promote.yml` | dispatch, optional weekly schedule | Opens or refreshes the `testing` to `stable` PR and posts the release gate, which records the digest that passed. |
| `smoke-test.yml` | called by `promote.yml`, dispatch | Installs the image with the pinned debknife live ISO into a 20G qcow2, boots it in QEMU/KVM, logs in over SSH. |
| `release.yml` | called by `build.yml` after the copy to stable, dispatch | Creates the GitHub Release `stable-YYYYMMDD(.N)` with SBOM diff and verification notes. |
| `sysext.yml` | push or PR touching sysext files, dispatch | Builds, VM-tests and publishes sysexts (#21). |
| `cleanup.yml` | monthly, dispatch | Prunes old GHCR images by a conservative rule. |
| `ci-lint.yml` | PR or push touching CI files | actionlint, SHA pins, shellcheck, tests of `scripts/ci`, pinned-fetches gate. |

Existing `pr-title.yml`, `docs-check.yml` and `lint-ujust.yml` (other PRs) are not changed.

## Job graph of `build.yml`

```
changes ──► multirunner (tuna-os/bst-ci: plan, core, chunks, element cache)
                │
                ▼
           build_final   export ► chunkify (chunkah) ► bootc lint ► push-image
                │
        ┌───────┼───────────┐
        ▼       ▼           ▼
      sign    scan        (testing and pull requests)
   (cosign,  (Trivy)
 SBOM, SLSA)

push to stable:  changes ──► copy (verify, oras tag) ──► release
                                   build-gate: one always-running check "build"
```

- `changes` runs `scripts/ci/changed.sh`. A pull request or a push to `testing` builds only when a build or VM-test input changed (`elements/`, `files/`, `include/`, `project.conf`, `Justfile`, `Containerfile`, `buildstream-ci.conf`, `scripts/ci/tags.sh`, `scripts/ci/debknife.sh`, `scripts/ci/smoke-vm.sh`, `scripts/ci/sysext-vm-test.sh`, `build.yml`). A push to `stable` never builds: it runs the `copy` job (see Promotion). A dispatch on `testing` or a feature branch builds; a dispatch on `stable` copies.
- `multirunner` calls `tuna-os/bst-ci/.github/workflows/multirunner-build.yml` at a commit SHA. It plans only the elements that no public cache (cache.projectbluefin.io, GNOME, freedesktop-sdk) has, builds them across runners and hands the BuildStream cache to `build_final` as archives and per-element artifacts on GHCR (`ghcr.io/huntedraven7/keel/cache-keel-*`, `bst-cache-keel`).
- `build_final` stays in this repo, so the signing identity is this repository. It runs the recipes of PR #27: `just bst build`, `just export`, `just chunkify` (chunkah, via bst-ci's `chunkify.sh`), `just lint`. It pushes with `bootc-build/push-image`.
- Rechunking uses the Justfile's `chunkify`, not the `bootc-build/chunka` action. chunkah needs the ownership manifest that the BuildStream build writes, and the Justfile already wires that up.
- Pull requests build and lint the image (the build jobs run on every non-fork pull request that changes a build input, so the result shows on the PR) and never push, sign or scan. Pull requests from forks are not built (the build needs `packages: write`).
- `build-gate` is the job to require in branch protection. It passes when every other job passed or was skipped.

## Tags

| Branch | Tags pushed |
|---|---|
| `testing` | `:testing`, `:testing-YYYYMMDD`, or `:testing-YYYYMMDD.N` when that day's tag exists |
| `stable` | `:stable`, `:stable-YYYYMMDD`, or `:stable-YYYYMMDD.N`, added to the digest that the promotion gate approved. Not built. |

`scripts/ci/tags.sh` computes them from the tags already in GHCR (N is the highest existing suffix plus one). A dated tag is never moved. On `testing` both tags point at one digest: the default tag is pushed and the dated tag is a server-side copy. On `stable` both are `oras tag` additions to the existing `:testing` digest. The same version string (`YYYYMMDD` or `YYYYMMDD.N`) goes into `/usr/lib/os-release` (`VERSION_ID`) and the `org.opencontainers.image.version` label through `OCI_IMAGE_VERSION`.

Because `:stable` is the `:testing` image, its `VERSION_ID` and version label read `testing-YYYYMMDD(.N)`'s date, and the release tag `stable-YYYYMMDD(.N)` is the promotion date.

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
  --certificate-identity-regexp '^https://github\.com/HuntedRaven7/Keel/\.github/workflows/build\.yml@refs/heads/testing$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify oci://ghcr.io/huntedraven7/keel:stable --repo HuntedRaven7/Keel
```

Only `build.yml` on `testing` signs. `:stable` carries the same signature, because cosign signatures and the GitHub attestations are stored by digest.

`scan` runs `bootc-build/scan-image` (Trivy) on the pushed digest and uploads SARIF to the Security tab. It reports and does not block: the action ignores `exit-code`. The scan runs after the push, not before, because the image is several GB and a pre-push scan needs an archive of it on a nearly full runner disk.

## Promotion: testing to stable

Follows ADR 0004 and Dakota. Nobody pushes to `stable`.

1. Run `promote.yml` (`gh workflow run promote.yml --ref testing`), or set the repository variable `KEEL_PROMOTE_SCHEDULE` to `true` to refresh the PR every Tuesday 06:00 UTC.
2. `prepare` compares the trees of `testing` and `stable`. When they are equal, or one branch does not exist yet, it ends with a notice. Otherwise it reads `:testing` from GHCR and checks two things: the `org.opencontainers.image.revision` label equals the tip of `testing`, and `cosign verify` accepts the digest.
3. `smoke` calls `smoke-test.yml` on that digest (only when the signature verified).
4. `promote` rebuilds the branch `auto/promote-testing-to-stable` as one commit on top of `stable` that carries the tree of `testing` (`scripts/ci/promote-branch.sh`, the method of `reusable-promote-squash.yml`), opens or edits the PR, renders its body with `render-pr-body`, fills the gate checklist with `render-gate-section`, and posts the commit status `keel/promotion-gate` on the branch.

The status is `success` only when the image is current, verified and the smoke test passed. Its description then holds the digest (`Verified and smoke-tested image sha256:...`). It is `failure` when the smoke test failed or the signature did not verify, and `pending` otherwise. Make it a required status on `stable`.

### What happens when the PR is merged: copy, not rebuild

A push to `stable` starts `build.yml`, whose `copy` job does not run BuildStream:

1. `scripts/ci/promotion-digest.sh` finds the merged promotion PR for the pushed commit, reads the newest `keel/promotion-gate` status on its head commit, requires `success` and takes the digest from the description. A commit that no gated promotion PR merged fails the job.
2. The image's `org.opencontainers.image.revision` commit must have the same tree as the stable commit.
3. `cosign verify` (identity: `build.yml` on `testing`) and `gh attestation verify` (SLSA provenance required, SPDX SBOM attestation warns when missing) run again on the digest.
4. `oras tag` adds `:stable` and `:stable-YYYYMMDD(.N)` to that digest. Nothing is pulled or pushed, so the digest cannot change. The job checks with `oras resolve` that both tags give the same digest, then runs `cosign verify` on the `stable` and dated tags.
5. Before tagging, `copy` looks up the `sbom-keel` artifact of the `testing` run that built the commit (kept 90 days). If it expired or is missing, it falls back to the SPDX SBOM attached to the digest (`oras pull --artifact-type application/vnd.spdx+json`) and passes an empty `run_id` to `release.yml`, which then pulls the SBOM by digest itself.

So `:stable` is the exact image that was tested. A re-run of the job after success adds the next `.N` dated tag for the same digest.

There is no automatic rollback. To roll back, revert on `testing` through a PR and promote again. Do not move `:stable` by hand.

The promotion branch is pushed with `GITHUB_TOKEN`, so GitHub starts no workflows for it. Checks that run on pull requests (title lint) will not appear on the promotion PR. Either require only `keel/promotion-gate` there, or close and reopen the PR to start them.

## Releases

`release.yml` runs after a signed stable push. It creates the release directly with `gh release create`, attaching `keel.spdx.json` from the `sbom-keel` artifact of the `testing` run that built the digest (or pulling the attached SPDX SBOM by digest when `run_id` is empty). To redo one: `gh workflow run release.yml -f tag=stable-20260514 -f run_id=<build run id>` (omit `-f run_id` to use the SBOM attached to the image). `generate-release-notes` (git-cliff) is not used: it accepts only `v1.2.3` tags and needs a `cliff.toml`.

The previous tag for the release notes is filtered to `stable-*` explicitly. `bootc-build/create-release` is not used because it takes the newest release unconditionally, which would be a `sysext-<level>` release (created with `--latest=false`, no SBOM asset).

## Sysext pipeline (#21)

`scripts/ci/sysexts.json` lists the sysexts: `keel-docker`, `keel-tailscale`, `keel-netbird` (elements in PR #29) and `keel-k3s`, `keel-kubeadm` (PR #28, renamed there from `k3s.bst` and `kubernetes.bst`). The element of each is `elements/sysext/<name>.bst`. An entry whose element file is missing is skipped, so this workflow can merge first.

**Prerequisite:** PR #29 must land before `sysext.yml` can pack a root tree. `scripts/ci/sysext-pack.sh` calls `scripts/sysext/build.sh --tree <dir> --arch <arch> --output <out> <name>` and validates with `scripts/sysext/verify.sh`; when those files are missing it refuses with an explicit error instead of falling back to a plain squashfs. The `build` job installs `erofs-utils`, `systemd-repart`, `systemd-container`, `cryptsetup-bin` and `fdisk`, and exports `SYSEXT_LEVEL: '26.08'` so the level-skew guard is active.

Element contract: `bst artifact checkout` yields either one `*.raw` image or a root file system. Both need `usr/lib/extension-release.d/extension-release.<name>` with `SYSEXT_LEVEL` (and `ARCHITECTURE`, when present, equal to the job's arch); the `keel-` prefix in the name comes from the elements (`extension: keel-<name>` in PR #29). A root file system is packed by `scripts/sysext/build.sh` into a deterministic GPT + EROFS + dm-verity DDI (`<name>-<level>-<arch>.raw` and `.raw.sha256`); a ready `.raw` is validated with `scripts/sysext/verify.sh` when it is present and used as is.

| Job | What |
|---|---|
| `matrix` | `sysext-matrix.sh` expands the file to name and arch jobs. |
| `build` | `just bst build` and checkout, then `sysext-pack.sh` writes `<name>-<level>-<arch>.raw` and `.sha256` (`<hex>  <file>`). The level comes from the extension-release file. |
| `vm-test` | x86_64 only. `sysext-vm-test.sh` installs the branch image with the pinned debknife live ISO into a 20G qcow2, boots it, merges and unmerges the sysext, sets the host `SYSEXT_LEVEL` to another value and checks that the merge then refuses the sysext. When `files/just/lib/keel-common.sh` (PR #25) exists, it also runs that file's `check_level` for the right and wrong level. |
| `publish` | `sysext-publish.sh` uploads to the release `sysext-<level>` (created on demand, not marked latest). Assets of the same name are replaced. |

This matches the layout that PR #25 assumes: tag `sysext-<level>`, asset `<name>-<level>-<arch>.raw`, checksum file `<asset>.sha256`.

Publishing happens on a push to `stable` that touched the sysext paths, or on a dispatch with `publish` ticked on `testing` (the escape hatch) or `stable`. Pull requests and pushes to `testing` build and test only. On a push to `stable` the VM test boots the promoted digest, not `:stable`, which `build.yml` may not have tagged yet. Assets are `<name>-<level>-<arch>.raw` and `<asset>.sha256` on the release `sysext-<level>` (`SYSEXT_LEVEL`, now 26.08), created with `--latest=false`. `publish` refuses while the VM test cannot run (debknife VM prerequisites missing), unless the repository variable `KEEL_SYSEXT_PUBLISH_UNTESTED` is `true`; that is an opt-out for runners without KVM. aarch64 sysexts are built and published but not booted: hosted arm64 runners are not assumed to offer KVM. aarch64 base image builds stay deferred (issue #35).

The names match PR #25 (`keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`) and PR #29's `scripts/sysext/build.sh`.

### Debknife VM tests

Installation lives in the standalone [HuntedRaven7/debknife](https://github.com/HuntedRaven7/debknife) repository (Apache-2.0, Debian 13 live ISO); Keel ships no installer code. `scripts/ci/debknife.sh` pins the ISO builder to commit `2be736e35db935d7166c18d21973fd134c6d8858` (Renovate-friendly comment), shallow-fetches that commit into a runner temp directory and runs `iso/build.sh` as root with `DEBKNIFE_CONFIG` pointing at a generated TOML preseed:

- `image` and `target_imgref` = the exact `IMAGE_REF` under test (tag or digest);
- `disk = "/dev/vda"`, `auto_install = true`, `acknowledge_destructive = true`, `reboot = true`;
- `hostname = "keel-ci-vm"`, `username = "keel-ci"`, `user_groups = ["sudo", "wheel"]`;
- a generated SHA-512 `user_password_hash` (a throwaway credential; login uses the key) and a per-run ed25519 SSH public key in `root_ssh_keys` and `user_ssh_keys`.

The preseed (mode 0600) and the SSH key pair stay on the runner in a 0700 temp directory removed with `sudo` when the test ends. `smoke-vm.sh` and `sysext-vm-test.sh` then create a 20G qcow2, boot with `qemu-system-x86_64 -enable-kvm -cdrom <iso> -drive ...,if=virtio` and wait for SSH as `keel-ci`. `smoke-vm.sh check` delegates to `debknife.sh check`, which requires `qemu-system-x86_64`, `qemu-img`, `ssh`, `ssh-keygen`, `openssl`, `curl`, `git`, `/dev/kvm` and root or passwordless sudo (`live-build` needs root); the workflows install `live-build` and `debootstrap` before that check.

The GHCR `keel` package is public, so debknife pulls the image inside the live ISO without credentials and no GHCR login step is needed. If a private registry is needed, an owner can set `DEBKNIFE_PULL_SECRET` to a path inside the live ISO holding a registry `auth.json` (or add `pull_secret = "/run/debknife/auth.json"` to the preseed). Select the VM runner with `KEEL_RUNNER` (and `KEEL_RUNNER_ARM` for aarch64 sysext builds); VM tests are x86_64 only and require `/dev/kvm`. `KEEL_SMOKE_TIMEOUT` sets the SSH wait in seconds (default 900).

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
| `HuntedRaven7/debknife` | `2be736e35db935d7166c18d21973fd134c6d8858` | `scripts/ci/debknife.sh` `DEBKNIFE_COMMIT` |
| bst2 container | digest `sha256:ca6001c4...5196cc` | `build.yml`, `sysext.yml`, Justfile |

The bst-ci pin is the one in the Justfile and in `tuna-os/bst-image-template`, so the multirunner and `chunkify.sh` come from the same commit. `check-pins.sh` fails when the three copies differ. Move all copies in one commit (the Justfile, `BST_CI_COMMIT`, the `uses:` line, this table).

The pin moved from `259a0db3` to `2daee3ba` after reading the bst-ci diff. No input of `multirunner-build.yml` was renamed or removed (new optional ones: `prune_public_cached`, `core_runner_label`, `extra_final_targets`). `chunkify.sh` keeps `[options] <image_ref>` and `--project-dir` (it gained `--oci-dir`, `--output-oci`, `--compressed`, `--version-id`, `--remove`, `--label`, `--variant`), so the Justfile `chunkify` recipe is unchanged. `build_final` changed: the plan's key lists come from the `plan_artifact` output (a plan of about 1,100 elements overflows `element_keys`), and the stage archives are restored from `cache_keys` and `cache_tag` (a branch other than the default writes under `ref-<hash>`). `cache_refs` is computed in bst-ci's planning job but not exported as a reusable-workflow output, so `build_final` reconstructs the exact chunk ref locally with `cas_transport.py ref` and `CACHE_KEY_PREFIX + cache_keys[chunk]`.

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
| `copy` | `contents: read`, `packages: write`, `pull-requests: read`, `statuses: read`, `actions: read`, `attestations: read` |
| `release` | `contents: write`, `actions: read`, `packages: read` |
| `promote` | `contents: write`, `pull-requests: write`, `statuses: write` |
| `smoke` | `contents: read` |
| `vm-test` | `contents: read`, `pull-requests: read`, `statuses: read` (the stable-promotion digest) |
| sysext `build` | `contents: read` |
| sysext `publish` | `contents: write` |
| `cleanup` | `packages: write` |

Optional repository variables: `KEEL_RUNNER`, `KEEL_RUNNER_ARM`, `KEEL_PROMOTE_SCHEDULE`, `KEEL_CLEANUP_LIVE`, `KEEL_SYSEXT_PUBLISH_UNTESTED`, `KEEL_SMOKE_TIMEOUT`, `DEBKNIFE_PULL_SECRET`.

## Repository settings the owner must change

These need admin rights. The default branch rename (`main` to `testing`) and the creation of `stable` are done. Still needed:

1. Branch protection or rulesets:
   - `testing`: require a pull request, require the checks `build` (from `build.yml`), `lint` (from `ci-lint.yml`) and the PR title check, block force pushes and deletion.
   - `stable`: require a pull request, require the status `keel/promotion-gate`, block force pushes and deletion, allow no direct pushes. A direct push would have no gated digest, and the `copy` job would fail on it. Do not enable "require branches to be up to date" if it blocks the promotion branch, which is rebuilt on `stable`.
2. Settings, Actions, General: set "Workflow permissions" to read-only, and tick "Allow GitHub Actions to create and approve pull requests" (`promote.yml` opens the PR).
3. GHCR package `keel`: after the first push, set visibility to Public (installed systems pull without credentials; `build_final` warns while it is private) and link it to the repository, keeping the repository's access at Write under Package settings, "Manage Actions access". The `copy` job needs that Write access to tag.
4. Security: enable code scanning if the repository is private and `scan` should upload SARIF.
5. Optional: set the repository variables above.

## How to rerun

| Need | Command |
|---|---|
| Rebuild testing | `gh workflow run build.yml --ref testing`. Add `-f push_image=false` for a build without a push. |
| Redo the copy to stable | `gh workflow run build.yml --ref stable` (needs the merged promotion PR of the stable tip) |
| Re-run failed jobs | `gh run rerun <run id> --failed`. `build_final` computes the tags again, so a re-run after a successful push gets the next `.N` tag. |
| Open or refresh the promotion PR | `gh workflow run promote.yml --ref testing` |
| Redo a stable release | `gh workflow run release.yml -f tag=stable-YYYYMMDD -f run_id=<testing build run id>` |
| One sysext, published | `gh workflow run sysext.yml --ref stable -f only=keel-docker -f publish=true` |
| Smoke test an image | `gh workflow run smoke-test.yml -f image=ghcr.io/huntedraven7/keel:testing` |
| Prune images, dry run | `gh workflow run cleanup.yml` |
| Run the script tests locally | `scripts/ci/test-*.sh` (including `test-debknife.sh`) and `scripts/ci/check-pins.sh` |

## What is verified

Static checks, run on a workstation (nothing was built there, by the owner's instruction): `actionlint` 1.7.12 passes on every workflow; `sysexts.json` parses; shellcheck passes on `scripts/ci/*.sh`; the script tests pass (tags, change detection including the stable copy rule and the debknife CI scripts, `debknife.sh check` against stubbed tools, promotion branch rebuild, promotion digest lookup against a stub `gh`, sysext matrix and element paths, packing with stubs for PR #29's packer, publishing against a stub `gh`); `check-pins.sh` passes; every `uses:` SHA resolves through the GitHub API and every `with:` key exists in the pinned `action.yml` or reusable workflow.

Unverified, left to CI: any workflow run. By job: `build.yml` `multirunner` and `build_final` (the new bst-ci pin, `plan_artifact` and reconstructed cache refs handling, `just export`, `just chunkify`, `just lint`, push), `sign` (keyless signing, attestations), `scan`, `copy` (`oras tag` with `GITHUB_TOKEN`, `gh attestation verify` flags and the SPDX predicate type, `cosign verify` on the stable tag, SBOM fallback), `release` (direct `gh release create`), `promote.yml` (PR creation, the status description with the digest), `smoke-test.yml` and sysext `vm-test` (they need a runner with `/dev/kvm`, the debknife Gems APT repo and a pushed image), sysext `build` (needs the elements of PR #28 and #29 and PR #29's `scripts/sysext/build.sh`), `cleanup.yml`. The pull request build jobs show most of this on PR #30 once the owner reads them.

Known gaps:

- The image is built for x86_64 only. aarch64 base builds stay deferred (issue #35). aarch64 sysexts are built without VM tests.
- Sysext root-tree packing waits for PR #29 (`scripts/sysext/build.sh` and `verify.sh`).
- The first promotion needs a gated PR. A direct push to `stable` fails the `copy` job.
