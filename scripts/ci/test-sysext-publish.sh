#!/usr/bin/env bash
# Tests for sysext-publish.sh with a stub `gh`. Usage: scripts/ci/test-sysext-publish.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

mkdir -p "$tmp/bin" "$tmp/dist"
cat >"$tmp/bin/gh" <<'S'
#!/usr/bin/env bash
echo "gh $*" >>"$STUB_LOG"
[[ $1 == release && $2 == view ]] && exit 1   # no release exists yet
exit 0
S
chmod +x "$tmp/bin/gh"
export STUB_LOG="$tmp/log" PATH="$tmp/bin:$PATH" GITHUB_REPOSITORY=o/r GITHUB_SHA=abc GH_TOKEN=x
for f in keel-docker-26.08-x86_64.raw keel-docker-26.08-aarch64.raw keel-k3s-26.08-x86_64.raw keel-kubeadm-26.08-aarch64.raw keel-docker-27.01-x86_64.raw; do
    echo "$f" >"$tmp/dist/$f"
    (cd "$tmp/dist" && sha256sum "$f" >"$f.sha256")
done
"$here/sysext-publish.sh" "$tmp/dist" >/dev/null
[[ $(grep -c 'release create' "$tmp/log") == 2 ]] && ok "one release per level" || bad "release create count"
grep -q 'release create sysext-26.08 ' "$tmp/log" && grep -q 'release create sysext-27.01 ' "$tmp/log" && ok "tags are sysext-<level>" || bad "tags"
grep -q -- '--latest=false' "$tmp/log" && ok "not marked latest" || bad "latest"
up=$(grep 'release upload sysext-26.08' "$tmp/log")
grep -q 'keel-k3s-26.08-x86_64.raw.sha256' <<<"$up" && ok "sha256 uploaded with the image" || bad "sha256 upload"
grep -q 'keel-kubeadm-26.08-aarch64.raw.sha256' <<<"$up" && ok "keel-kubeadm uploaded" || bad "keel-kubeadm upload"
up=$(grep 'release upload sysext-27.01' "$tmp/log")
grep -q 'keel-k3s' <<<"$up" && bad "levels mixed up" || ok "levels stay apart"

echo tamper >>"$tmp/dist/keel-k3s-26.08-x86_64.raw"
if "$here/sysext-publish.sh" "$tmp/dist" >/dev/null 2>&1; then bad "tampered file accepted"; else ok "tampered file refused"; fi
echo x >"$tmp/dist/other-1-x86_64.raw"; : >"$tmp/dist/other-1-x86_64.raw.sha256"
rm "$tmp/dist/keel-k3s-26.08-x86_64.raw"*
if "$here/sysext-publish.sh" "$tmp/dist" >/dev/null 2>&1; then bad "unknown name accepted"; else ok "unknown name refused"; fi
exit "$fail"
