#!/usr/bin/env bash
# Find the :testing digest that the promotion gate verified and smoke-tested,
# for a commit that landed on stable. Licensed under Apache-2.0 (see LICENSE).
#
#   promotion-digest.sh COMMIT_SHA
#
# promote.yml records the digest in the description of the commit status
# `keel/promotion-gate` on the promotion branch, and only when the status is
# `success`. This script walks from the commit on stable to the merged
# promotion PR, to that PR's head commit, to the newest gate status there.
# It refuses anything else: a commit that no promotion PR merged, a PR from
# another branch, a gate that is not `success`, a description without a digest.
#
# Environment: GITHUB_REPOSITORY, GH_TOKEN (for `gh api`), and optionally
#   TARGET_BRANCH (default stable), PROMOTION_BRANCH (default
#   auto/promote-testing-to-stable), GATE_CONTEXT (default keel/promotion-gate).
# Output (KEY=VALUE, fit for $GITHUB_OUTPUT):
#   digest=sha256:<64 hex>
#   pr=<number>
#   gate_sha=<head commit of the promotion branch that carries the status>
set -euo pipefail

sha=${1:?usage: promotion-digest.sh COMMIT_SHA}
repo=${GITHUB_REPOSITORY:?}
target=${TARGET_BRANCH:-stable}
branch=${PROMOTION_BRANCH:-auto/promote-testing-to-stable}
context=${GATE_CONTEXT:-keel/promotion-gate}
die() { echo "promotion-digest: $*" >&2; exit 1; }
[[ $sha =~ ^[0-9a-f]{40}$ ]] || die "bad commit '$sha'"

prs=$(gh api "repos/${repo}/commits/${sha}/pulls") || die "cannot list the pull requests of $sha"
pr=$(jq -c --arg t "$target" --arg b "$branch" \
    '[.[] | select(.merged_at != null and .base.ref == $t and .head.ref == $b)] | first // empty' <<<"$prs")
[[ -n $pr ]] || die "$sha was not merged by a promotion PR ($branch into $target); nothing to copy. Use the promote workflow, then merge its PR."
number=$(jq -r '.number' <<<"$pr")
head=$(jq -r '.head.sha' <<<"$pr")
[[ $head =~ ^[0-9a-f]{40}$ ]] || die "PR #$number has no head commit"

statuses=$(gh api "repos/${repo}/commits/${head}/statuses") || die "cannot read the statuses of $head"
# The API lists newest first; the newest status of the context is the verdict.
gate=$(jq -c --arg c "$context" '[.[] | select(.context == $c)] | first // empty' <<<"$statuses")
[[ -n $gate ]] || die "PR #$number: no $context status on $head"
state=$(jq -r '.state' <<<"$gate")
[[ $state == success ]] || die "PR #$number: $context is '$state' on $head, not success"
digest=$(jq -r '.description // ""' <<<"$gate" | grep -Eo 'sha256:[0-9a-f]{64}' | head -n 1 || true)
[[ -n $digest ]] || die "PR #$number: the $context description holds no image digest"

echo "digest=$digest"
echo "pr=$number"
echo "gate_sha=$head"
