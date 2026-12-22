---
name: triage-ci-failure
description: Diagnose a failing GitHub Actions run in Keel and report or fix the cause.
---

# triage-ci-failure

Status: most Keel CI is planned (issue #4, #21). Today only `docs-check.yml` exists, and it never fails. Use `export PATH=$PATH:/home/linuxbrew/.linuxbrew/bin`.

1. Find the run: `gh run list -R HuntedRaven7/Keel --limit 10`, then `gh run view RUN_ID -R HuntedRaven7/Keel --log-failed`.
2. Classify:
   - Infrastructure: runner label missing (`ubuntu-26.04` is unverified, fall back to `ubuntu-24.04`), runner out of disk, registry or network timeout. Re-run once with `gh run rerun RUN_ID --failed`.
   - Upstream: Dakota or freedesktop-sdk junction broke. Pin the junction to the last green commit (see `update-base-image`).
   - Build cache: BuildStream cache miss or corruption through bst-ci. Check the bst-ci inputs.
   - Test: VM boot smoke test or sysext merge test failed. Get the VM console log artifact. Do not weaken the test to make it pass.
   - Lint: shellcheck, YAML or PR title (Conventional Commits).
3. Find the first failing step, not the last. Quote the error line in your report.
4. Fix in a PR with the root cause. Never skip, disable or loosen a check without saying so in the PR.
5. If the cause is not yours to fix, comment on the related issue with the run URL and the error line. For a new problem, use `create-issue`.
6. Add a `CHANGELOG.md` entry if behavior changed. Update `docs/ci.md` if you learned a recurring failure mode.
