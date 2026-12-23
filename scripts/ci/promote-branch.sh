#!/usr/bin/env bash
# Rebuild the promotion branch: one commit on top of origin/TARGET whose tree
# is exactly origin/SOURCE's tree. Merging it into TARGET makes TARGET equal to
# SOURCE without merge conflicts, as projectbluefin/actions
# reusable-promote-squash.yml does. Licensed under Apache-2.0 (see LICENSE).
#
#   promote-branch.sh SOURCE TARGET PROMOTION_BRANCH [--no-push]
#
# Needs a clone with origin/SOURCE and origin/TARGET fetched and a git
# identity (user.name, user.email) configured. Pushes with --force-with-lease.
#
# Output (KEY=VALUE):
#   sync_needed=true|false   the trees differ
#   promoted=true|skipped|false
#       true     branch rebuilt and pushed
#       skipped  the branch already holds this tree; not pushed, so PR approvals stay
#       false    nothing to promote
#   branch_sha=<sha of the promotion branch>   (when promoted is true or skipped)
set -euo pipefail

src=${1:?usage: promote-branch.sh SOURCE TARGET PROMOTION_BRANCH [--no-push]}
dst=${2:?}
branch=${3:?}
push=true
[[ ${4:-} == --no-push ]] && push=false

for b in "$src" "$dst"; do
    git rev-parse --verify --quiet "origin/${b}^{commit}" >/dev/null || { echo "promote-branch: origin/$b not found" >&2; exit 1; }
done

if [[ $(git rev-parse "origin/${src}^{tree}") == "$(git rev-parse "origin/${dst}^{tree}")" ]]; then
    echo "sync_needed=false"
    echo "promoted=false"
    exit 0
fi
echo "sync_needed=true"

git checkout -q -B "$branch" "origin/${dst}"
git checkout "origin/${src}" -- .
git add -A
# Files deleted in SOURCE must be deleted here too.
git diff --name-only --diff-filter=D "origin/${dst}" "origin/${src}" | xargs -r git rm -q -f --ignore-unmatch -- || true
git add -A
if git diff --cached --quiet; then
    echo "promoted=false"
    exit 0
fi

new_tree=$(git write-tree)
existing_tree=$(git rev-parse --verify --quiet "origin/${branch}^{tree}" || true)
if [[ -n $existing_tree && $new_tree == "$existing_tree" ]]; then
    # A force-push dismisses approvals even when the tree is the same.
    echo "promoted=skipped"
    echo "branch_sha=$(git rev-parse "origin/${branch}")"
    exit 0
fi

git commit -q -m "chore: promote ${src} to ${dst}"
if [[ $push == true ]]; then
    git push --force-with-lease "origin" "$branch"
fi
echo "promoted=true"
echo "branch_sha=$(git rev-parse HEAD)"
