#!/usr/bin/env bash
# Turn a checked-out sysext element into the release asset
# <name>-<level>-<arch>.raw and its .sha256.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   sysext-pack.sh NAME ARCH CHECKOUT_DIR OUT_DIR
#
# CHECKOUT_DIR is the `bst artifact checkout` of the element. It holds either
#   - one <something>.raw image (used as is), or
#   - a root file system (packed as squashfs, zstd, files owned by root).
# Either way /usr/lib/extension-release.d/extension-release.NAME must carry
# SYSEXT_LEVEL; its value is the <level> in the file name, so the name can never
# disagree with the metadata. If ARCHITECTURE is set it must match ARCH.
#
# The .sha256 file is "<hex>  <asset>", the form that ujust (PR #25) checks.
# Environment: SYSEXT_LEVEL (optional) must equal the file's value when set.
# Output (KEY=VALUE): file=<path> level=<level> sha256=<hex>
set -euo pipefail

name=${1:?usage: sysext-pack.sh NAME ARCH CHECKOUT_DIR OUT_DIR}
arch=${2:?}
dir=${3:?}
out=${4:?}
die() { echo "sysext-pack: $*" >&2; exit 1; }

[[ $name =~ ^keel-[a-z0-9]+(-[a-z0-9]+)*$ ]] || die "bad name '$name'"
case $arch in x86_64) want_arch=x86-64 ;; aarch64) want_arch=arm64 ;; *) die "bad arch '$arch'" ;; esac
[[ -d $dir ]] || die "$dir is not a directory"
mkdir -p "$out"

rel=usr/lib/extension-release.d/extension-release.$name
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

shopt -s nullglob
raws=("$dir"/*.raw)
shopt -u nullglob
if ((${#raws[@]} == 1)); then
    src=${raws[0]}
    if ! unsquashfs -n -q -cat "$src" "$rel" >"$tmp/release" 2>/dev/null; then
        systemd-dissect --copy-from "$src" "/$rel" "$tmp/release" 2>/dev/null ||
            die "cannot read $rel from $src"
    fi
elif ((${#raws[@]} > 1)); then
    die "more than one .raw in $dir"
else
    [[ -f $dir/$rel && ! -L $dir/$rel ]] || die "$dir/$rel is missing (every sysext needs its extension-release file)"
    cp "$dir/$rel" "$tmp/release"
    src=""
fi

get() { sed -n "s/^$1=//p" "$tmp/release" | head -n 1 | sed -e 's/^"//' -e 's/"$//'; }
level=$(get SYSEXT_LEVEL)
[[ -n $level ]] || die "extension-release.$name has no SYSEXT_LEVEL"
[[ $level =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected SYSEXT_LEVEL '$level'"
# CI exports SYSEXT_LEVEL (the host's level, 26.08); a skewed element is refused.
[[ -z ${SYSEXT_LEVEL:-} || $SYSEXT_LEVEL == "$level" ]] || die "extension-release.$name has SYSEXT_LEVEL=$level but the job expects $SYSEXT_LEVEL"
got_arch=$(get ARCHITECTURE)
[[ -z $got_arch || $got_arch == "$want_arch" ]] || die "ARCHITECTURE=$got_arch but the job builds $arch ($want_arch)"

asset=$name-$level-$arch.raw
if [[ -n $src ]]; then
    cp "$src" "$out/$asset"
else
    mksquashfs "$dir" "$out/$asset" -quiet -noappend -comp zstd -all-root >/dev/null
fi
sum=$(sha256sum "$out/$asset" | awk '{print $1}')
echo "$sum  $asset" >"$out/$asset.sha256"
echo "file=$out/$asset"
echo "level=$level"
echo "sha256=$sum"
