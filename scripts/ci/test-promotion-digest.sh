#!/usr/bin/env bash
# Tests for promotion-digest.sh with a stub `gh`. Usage: scripts/ci/test-promotion-digest.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

merge=$(printf 'a%.0s' {1..40}) head=$(printf 'b%.0s' {1..40})
d1=sha256:$(printf '1%.0s' {1..64}) d2=sha256:$(printf '2%.0s' {1..64})
mkdir -p "$tmp/bin"
cat >"$tmp/bin/gh" <<'S'
#!/usr/bin/env bash
# gh api <path>: print the fixture for that path, or fail.
[[ $1 == api ]] || exit 2
f="$FIX/$(echo "$2" | tr '/' '_')"
[[ -f $f ]] || { echo "no fixture for $2" >&2; exit 1; }
cat "$f"
S
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" FIX="$tmp/fix" GITHUB_REPOSITORY=o/r GH_TOKEN=x
mkdir -p "$FIX"
put() { printf '%s' "$2" >"$FIX/$(echo "$1" | tr '/' '_')"; }
pr() { # head_ref base_ref merged_at
    echo "[{\"number\":7,\"merged_at\":$3,\"base\":{\"ref\":\"$2\"},\"head\":{\"ref\":\"$1\",\"sha\":\"$head\"}}]"
}
st() { echo "[{\"context\":\"$1\",\"state\":\"$2\",\"description\":\"$3\"}]"; }

put "repos/o/r/commits/$merge/pulls" "$(pr auto/promote-testing-to-stable stable '"2026-01-01T00:00:00Z"')"
# Newest status first: a later success supersedes an earlier failure.
put "repos/o/r/commits/$head/statuses" "[{\"context\":\"keel/promotion-gate\",\"state\":\"success\",\"description\":\"Gate passed for $d2\"},{\"context\":\"other\",\"state\":\"success\",\"description\":\"$d1\"},{\"context\":\"keel/promotion-gate\",\"state\":\"failure\",\"description\":\"old $d1\"}]"
out=$("$here/promotion-digest.sh" "$merge")
[[ $(sed -n 's/^digest=//p' <<<"$out") == "$d2" ]] && ok "digest of the newest gate status" || bad "digest: $out"
[[ $(sed -n 's/^pr=//p' <<<"$out") == 7 ]] && ok "PR number" || bad "pr"

refuse() { # name
    if "$here/promotion-digest.sh" "$merge" >/dev/null 2>&1; then bad "$1 accepted"; else ok "$1 refused"; fi
}
put "repos/o/r/commits/$head/statuses" "$(st keel/promotion-gate pending "Gate not passed $d2")"
refuse "pending gate"
put "repos/o/r/commits/$head/statuses" "$(st keel/promotion-gate success "Gate passed")"
refuse "success without a digest"
put "repos/o/r/commits/$head/statuses" "$(st other success "Gate passed $d2")"
refuse "no gate status"
put "repos/o/r/commits/$head/statuses" "$(st keel/promotion-gate success "Gate passed $d2")"
put "repos/o/r/commits/$merge/pulls" "$(pr feat/x stable '"2026-01-01T00:00:00Z"')"
refuse "a PR from another branch"
put "repos/o/r/commits/$merge/pulls" "$(pr auto/promote-testing-to-stable stable null)"
refuse "an unmerged PR"
put "repos/o/r/commits/$merge/pulls" "[]"
refuse "a commit without a PR"
if "$here/promotion-digest.sh" nothex >/dev/null 2>&1; then bad "bad sha accepted"; else ok "bad sha refused"; fi
exit "$fail"
