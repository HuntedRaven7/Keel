#!/usr/bin/env bash
# Supply-chain checks for the CI definitions. Usage: scripts/ci/check-pins.sh
# Licensed under Apache-2.0 (see repository LICENSE).
#
# 1. Every `uses:` that is not a local path is pinned by a full 40-hex commit
#    SHA and carries a comment naming the version (`# v1.2.3`, or `# main`).
# 2. The tuna-os/bst-ci commit in build.yml (the `uses:` line and BST_CI_COMMIT)
#    equals `bst_ci_commit` in the Justfile.
# 3. Every bst2 image digest in the workflows equals `bst2_image` in the Justfile.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
fail=0
err() { echo "check-pins: $*" >&2; fail=1; }

files=$(find .github/workflows .github/actions -type f \( -name '*.yml' -o -name '*.yaml' \) 2>/dev/null | sort || true)
while IFS=: read -r file line text; do
    ref=$(sed -E 's/^[[:space:]]*(-[[:space:]]*)?uses:[[:space:]]*//' <<<"$text")
    spec=${ref%%[[:space:]]*}
    [[ $spec == ./* || $spec == docker://* ]] && continue
    if ! [[ $spec =~ @[0-9a-f]{40}$ ]]; then
        err "$file:$line: not pinned by a full commit SHA: $spec"
    elif ! [[ $ref =~ \#[[:space:]]*[A-Za-z0-9] ]]; then
        err "$file:$line: no version comment after the SHA: $spec"
    fi
done < <(xargs -r grep -nE '^[[:space:]]*(-[[:space:]]*)?uses:' <<<"$files" | sed -E 's/^([^:]+):([0-9]+):/\1:\2:/')

just_ci=$(sed -n 's/^bst_ci_commit := "\([0-9a-f]\{40\}\)".*/\1/p' Justfile)
just_bst2=$(sed -n 's/.*env("BST2_IMAGE", "\([^"]*\)").*/\1/p' Justfile)
[[ -n $just_ci ]] || err "bst_ci_commit not found in Justfile"
[[ -n $just_bst2 ]] || err "BST2_IMAGE default not found in Justfile"

build=.github/workflows/build.yml
if [[ -f $build ]]; then
    uses_ci=$(sed -n 's#.*uses: tuna-os/bst-ci/\.github/workflows/multirunner-build\.yml@\([0-9a-f]\{40\}\).*#\1#p' "$build" | sort -u)
    env_ci=$(sed -n 's/^ *BST_CI_COMMIT: *\([0-9a-f]\{40\}\).*/\1/p' "$build" | sort -u)
    [[ $uses_ci == "$just_ci" ]] || err "build.yml multirunner pin '$uses_ci' != Justfile bst_ci_commit '$just_ci'"
    [[ $env_ci == "$just_ci" ]] || err "build.yml BST_CI_COMMIT '$env_ci' != Justfile bst_ci_commit '$just_ci'"
fi

for wf in .github/workflows/*.yml; do
    bad=$(grep -E '^ *(BST2_IMAGE|bst2_image):' "$wf" | sed -E 's/^ *[A-Za-z_0-9]+: *//' | sort -u | grep -vxF "$just_bst2" || true)
    [[ -z $bad ]] || err "$wf: bst2 image differs from the Justfile: $bad"
done

[[ $fail -eq 0 ]] && echo "check-pins: ok"
exit "$fail"
