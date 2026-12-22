#!/usr/bin/env bash
# Tests for tags.sh. Usage: scripts/ci/test-tags.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # name expected-dated-tag channel date tags...
    local name=$1 want=$2 channel=$3 date=$4; shift 4
    printf '%s\n' "$@" >"$tmp/t"
    local got
    got=$("$here/tags.sh" --channel "$channel" --date "$date" --existing-tags "$tmp/t" | sed -n 's/^dated_tag=//p')
    if [[ $got == "$want" ]]; then echo "ok   $name"; else echo "FAIL $name: got '$got', want '$want'"; fail=1; fi
}
check "first build of the day"        testing-20260514    testing 20260514 testing testing-20260513
check "second build of the day"       testing-20260514.1  testing 20260514 testing testing-20260514
check "third build of the day"        testing-20260514.2  testing 20260514 testing-20260514 testing-20260514.1
check "gap in numbering"              testing-20260514.8  testing 20260514 testing-20260514 testing-20260514.7
check "ten is higher than nine"       testing-20260514.10 testing 20260514 testing-20260514 testing-20260514.9
check "stable ignores testing tags"   stable-20260514      stable  20260514 testing-20260514 stable
check "stable second build"           stable-20260514.1   stable  20260514 stable-20260514
check "no tags at all"                stable-20260514     stable  20260514 ""

printf 'testing\n' >"$tmp/t"
out=$("$here/tags.sh" --channel testing --date 20260514 --existing-tags "$tmp/t")
[[ $(sed -n 's/^tags=//p' <<<"$out") == "testing testing-20260514" ]] && echo "ok   tags list" || { echo "FAIL tags list"; fail=1; }
[[ $(sed -n 's/^version=//p' <<<"$out") == "20260514" ]] && echo "ok   version" || { echo "FAIL version"; fail=1; }
if "$here/tags.sh" --channel nightly --existing-tags "$tmp/t" 2>/dev/null; then echo "FAIL bad channel accepted"; fail=1; else echo "ok   bad channel refused"; fi
if "$here/tags.sh" --channel testing --date 2026-05-14 --existing-tags "$tmp/t" 2>/dev/null; then echo "FAIL bad date accepted"; fail=1; else echo "ok   bad date refused"; fi
exit "$fail"
