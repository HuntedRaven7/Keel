#!/usr/bin/env bash
# Tests for changed.sh. Usage: scripts/ci/test-changed.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
fail=0
git init -q "$tmp/r"; cd "$tmp/r"
mkdir -p docs elements scripts/ci installer
echo a >docs/a.md; echo a >elements/a.bst; git add -A; git commit -qm base
base=$(git rev-parse HEAD)
echo b >>docs/a.md; git commit -qam docs; docs=$(git rev-parse HEAD)
echo b >>elements/a.bst; git commit -qam element; elem=$(git rev-parse HEAD)
echo '#!/usr/bin/env bash' >scripts/ci/debknife.sh; git add -A; git commit -qm debknife; debknife=$(git rev-parse HEAD)
echo a >installer/old; git add -A; git commit -qm installer; old_installer=$(git rev-parse HEAD)

check() { # name expected event ref base head [push_image]
    local got
    got=$(EVENT_NAME=$3 REF_NAME=$4 BASE_SHA=$5 HEAD_SHA=$6 PUSH_IMAGE=${7:-true} "$here/changed.sh" 2>/dev/null | tr '\n' ' ')
    if [[ $got == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1: got '$got', want '$2'"; fail=1; fi
}
check "docs-only PR does not build"        "build=false push=false promote=false channel= "          pull_request feat/x "$base" "$docs"
check "element PR builds, never pushes"    "build=true push=false promote=false channel= "           pull_request feat/x "$base" "$elem"
check "debknife CI PR builds, never pushes" "build=true push=false promote=false channel= "          pull_request feat/x "$base" "$debknife"
check "installer/ path is not a build input" "build=false push=false promote=false channel= "        pull_request feat/x "$debknife" "$old_installer"
check "docs-only push to testing skips"    "build=false push=true promote=false channel=testing "    push testing "$base" "$docs"
check "element push to testing builds"     "build=true push=true promote=false channel=testing "     push testing "$base" "$elem"
check "push to stable copies, never builds" "build=false push=false promote=true channel=stable " push stable "$base" "$elem"
check "dispatch on stable promotes"        "build=false push=false promote=true channel=stable " workflow_dispatch stable "" "$elem"
check "dispatch on stable, push_image=false" "build=false push=false promote=false channel= " workflow_dispatch stable "" "$elem" false
check "dispatch on testing pushes"         "build=true push=true promote=false channel=testing "     workflow_dispatch testing "" "$elem"
check "dispatch with push_image=false"     "build=true push=false promote=false channel= "           workflow_dispatch testing "" "$elem" false
check "dispatch on a feature branch"       "build=true push=false promote=false channel= "           workflow_dispatch feat/x "" "$elem"
check "unknown base builds"                "build=true push=true promote=false channel=testing "     push testing 0000000000000000000000000000000000000000 "$docs"
exit "$fail"
