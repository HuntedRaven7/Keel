#!/usr/bin/env bash
# Tests for sysext-pack.sh. Needs mksquashfs and unsquashfs.
# Usage: scripts/ci/test-sysext-pack.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if ! command -v mksquashfs >/dev/null || ! command -v unsquashfs >/dev/null; then
    echo "SKIP squashfs-tools not installed"; exit 0
fi
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

mk() { # dir name level [extra line]
    mkdir -p "$1/usr/lib/extension-release.d" "$1/usr/bin"
    { echo "ID=_any"; echo "SYSEXT_LEVEL=$3"; [[ -z ${4:-} ]] || echo "$4"; } >"$1/usr/lib/extension-release.d/extension-release.$2"
    echo hi >"$1/usr/bin/hello"
}

mk "$tmp/tree" keel-docker 26.08
out=$("$here/sysext-pack.sh" keel-docker x86_64 "$tmp/tree" "$tmp/out")
[[ -f $tmp/out/keel-docker-26.08-x86_64.raw ]] && ok "file name carries the level and arch" || bad "file name: $out"
(cd "$tmp/out" && sha256sum -c keel-docker-26.08-x86_64.raw.sha256 >/dev/null) && ok "sha256 file verifies" || bad "sha256"
[[ $(unsquashfs -n -q -cat "$tmp/out/keel-docker-26.08-x86_64.raw" usr/bin/hello) == hi ]] && ok "image holds the tree" || bad "image content"

# A ready .raw is used as is, and its level is read from inside it.
mkdir -p "$tmp/rawdir"; mk "$tmp/inner" keel-k3s 27.01 "ARCHITECTURE=arm64"
mksquashfs "$tmp/inner" "$tmp/rawdir/k3s.raw" -quiet -noappend >/dev/null
out=$("$here/sysext-pack.sh" keel-k3s aarch64 "$tmp/rawdir" "$tmp/out")
[[ -f $tmp/out/keel-k3s-27.01-aarch64.raw ]] && ok "prebuilt .raw" || bad "prebuilt .raw: $out"

mk "$tmp/kubeadm" keel-kubeadm 26.08 "ARCHITECTURE=x86-64"
out=$("$here/sysext-pack.sh" keel-kubeadm x86_64 "$tmp/kubeadm" "$tmp/out")
[[ -f $tmp/out/keel-kubeadm-26.08-x86_64.raw && -f $tmp/out/keel-kubeadm-26.08-x86_64.raw.sha256 ]] && ok "keel-kubeadm asset and .sha256" || bad "keel-kubeadm: $out"
[[ $(cat "$tmp/out/keel-kubeadm-26.08-x86_64.raw.sha256" | awk '{print $2}') == keel-kubeadm-26.08-x86_64.raw ]] && ok ".sha256 names the asset" || bad ".sha256 content"

# Refusals.
# The release file must be named after the image: extension-release.docker does not fit keel-docker.
mk "$tmp/oldname" docker 26.08
if "$here/sysext-pack.sh" keel-docker x86_64 "$tmp/oldname" "$tmp/o2" >/dev/null 2>&1; then bad "extension-release.docker accepted for keel-docker"; else ok "extension-release name must match the sysext name"; fi
# SYSEXT_LEVEL in the environment, when set, must equal the file's.
if SYSEXT_LEVEL=27.01 "$here/sysext-pack.sh" keel-docker x86_64 "$tmp/tree" "$tmp/o2" >/dev/null 2>&1; then bad "level skew accepted"; else ok "SYSEXT_LEVEL env mismatch refused"; fi
SYSEXT_LEVEL=26.08 "$here/sysext-pack.sh" keel-docker x86_64 "$tmp/tree" "$tmp/o3" >/dev/null && ok "SYSEXT_LEVEL env match accepted" || bad "level match refused"
mk "$tmp/skew" keel-docker 26.08 "ARCHITECTURE=arm64"
if "$here/sysext-pack.sh" keel-docker x86_64 "$tmp/skew" "$tmp/o2" >/dev/null 2>&1; then bad "arch mismatch accepted"; else ok "ARCHITECTURE mismatch refused"; fi
mkdir -p "$tmp/nolevel/usr/lib/extension-release.d"; echo ID=_any >"$tmp/nolevel/usr/lib/extension-release.d/extension-release.keel-docker"
if "$here/sysext-pack.sh" keel-docker x86_64 "$tmp/nolevel" "$tmp/o2" >/dev/null 2>&1; then bad "missing SYSEXT_LEVEL accepted"; else ok "missing SYSEXT_LEVEL refused"; fi
mkdir -p "$tmp/norel/usr"
if "$here/sysext-pack.sh" keel-docker x86_64 "$tmp/norel" "$tmp/o2" >/dev/null 2>&1; then bad "missing release file accepted"; else ok "missing release file refused"; fi
if "$here/sysext-pack.sh" docker x86_64 "$tmp/tree" "$tmp/o2" >/dev/null 2>&1; then bad "unprefixed name accepted"; else ok "unprefixed name refused"; fi
exit "$fail"
