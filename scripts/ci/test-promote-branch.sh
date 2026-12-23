#!/usr/bin/env bash
# Tests for promote-branch.sh and tree-diff.sh against a throwaway repo.
# Usage: scripts/ci/test-promote-branch.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

git init -q --bare "$tmp/origin.git"
git clone -q "$tmp/origin.git" "$tmp/w" 2>/dev/null
cd "$tmp/w"
git checkout -q -b stable
echo one >a; echo gone >b; git add -A; git commit -qm init; git push -q origin stable
git checkout -q -b testing; echo two >a; git rm -q b; echo new >c; git add -A; git commit -qm change; git push -q origin testing
git fetch -q origin

out=$("$here/promote-branch.sh" testing stable auto/promote-testing-to-stable)
grep -q '^promoted=true$' <<<"$out" && ok "first run pushes" || bad "first run pushes: $out"
git fetch -q origin
[[ $(git rev-parse 'origin/auto/promote-testing-to-stable^{tree}') == "$(git rev-parse 'origin/testing^{tree}')" ]] && ok "tree equals testing" || bad "tree equals testing"
[[ $(git rev-parse origin/auto/promote-testing-to-stable^) == "$(git rev-parse origin/stable)" ]] && ok "parent is stable" || bad "parent is stable"

out=$("$here/promote-branch.sh" testing stable auto/promote-testing-to-stable)
grep -q '^promoted=skipped$' <<<"$out" && ok "same tree is not pushed again" || bad "same tree is not pushed again: $out"

git checkout -q testing; echo three >d; git add -A; git commit -qm more; git push -q origin testing; git fetch -q origin
out=$("$here/promote-branch.sh" testing stable auto/promote-testing-to-stable)
grep -q '^promoted=true$' <<<"$out" && ok "new content is pushed" || bad "new content is pushed: $out"

git checkout -q stable; git reset -q --hard origin/testing; git push -q -f origin stable; git fetch -q origin
out=$("$here/promote-branch.sh" testing stable auto/promote-testing-to-stable)
grep -q '^sync_needed=false$' <<<"$out" && ok "identical trees need no promotion" || bad "identical trees: $out"

d=$("$here/tree-diff.sh" origin/stable~1 origin/stable 2>/dev/null || true)
[[ -n $d ]] && jq -e '.files_changed >= 0' <<<"$d" >/dev/null && ok "tree-diff emits JSON" || bad "tree-diff emits JSON: $d"
d=$("$here/tree-diff.sh" 4b825dc642cb6eb9a060e54bf8d69288fbee4904 origin/testing)
[[ $(jq .files_changed <<<"$d") == 3 ]] && ok "tree-diff counts files" || bad "tree-diff counts files: $d"
exit "$fail"
