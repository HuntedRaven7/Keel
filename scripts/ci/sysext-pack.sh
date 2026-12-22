#!/usr/bin/env bash
# Turn a checked-out sysext element into the release asset
# <name>-<level>-<arch>.raw and its .sha256.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   sysext-pack.sh NAME ARCH CHECKOUT_DIR OUT_DIR
#
# CHECKOUT_DIR is the `bst artifact checkout` of the element. It holds either
#   - one <something>.raw image (used as is), or
#   - a root file system (packed by scripts/sysext/build.sh as a deterministic
#     GPT + EROFS + dm-verity DDI).
# Either way /usr/lib/extension-release.d/extension-release.NAME must carry
# SYSEXT_LEVEL; its value is the <level> in the file name, so the name can never
# disagree with the metadata. If ARCHITECTURE is set it must match ARCH.
#
# The .sha256 file is "<hex>  <asset>", the form that ujust (PR #25) checks.
# Environment: SYSEXT_LEVEL (optional) must equal the file's value when set.
# Output (KEY=VALUE): file=<path> level=<level> sha256=<hex>
#
# Prerequisite for root trees: PR #29's scripts/sysext/build.sh and verify.sh
# must land first. There is no squashfs fallback: the released format is the
# DDI that PR #29 builds and verifies.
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
# build.sh changes to the repository root before using --tree and --output.
dir=$(cd -- "$dir" && pwd)
out=$(cd -- "$out" && pwd)
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
builder="$root/scripts/sysext/build.sh"
verifier="$root/scripts/sysext/verify.sh"

rel=usr/lib/extension-release.d/extension-release.$name
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Read extension-release from a .raw image: EROFS DDI (PR #29) first, then
# systemd-dissect, then legacy squashfs. Prints the file to stdout.
read_raw_release() {
    local image=$1 start type offset
    if command -v sfdisk >/dev/null 2>&1 && command -v dump.erofs >/dev/null 2>&1; then
        while read -r _ start _ type _; do
            case ${type^^} in
                4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709|B921B045-1DF0-41C3-AF44-4C6F280D3FAE)
                    offset=$((start * 512))
                    if dump.erofs --cat --path="/$rel" --offset="$offset" "$image" 2>/dev/null; then
                        return 0
                    fi
                    ;;
            esac
        done < <(sfdisk -d -- "$image" 2>/dev/null | awk '
            /^[^ ]+ *: *start=/ {
                line = $0; gsub(/[,=:]/, " ", line)
                n = split(line, f, " "); start = type = ""
                for (i = 1; i <= n; i++) {
                    if (f[i] == "start") start = f[i + 1]
                    if (f[i] == "type") type = f[i + 1]
                }
                print "1", start, "0", type, ""
            }')
    fi
    if command -v systemd-dissect >/dev/null 2>&1 &&
       systemd-dissect --copy-from "$image" "/$rel" "$tmp/dissected" 2>/dev/null; then
        cat -- "$tmp/dissected"
        return 0
    fi
    if command -v unsquashfs >/dev/null 2>&1 &&
       unsquashfs -n -q -cat "$image" "$rel" 2>/dev/null; then
        return 0
    fi
    return 1
}

shopt -s nullglob
raws=("$dir"/*.raw)
shopt -u nullglob
if ((${#raws[@]} > 1)); then
    die "more than one .raw in $dir"
fi

if ((${#raws[@]} == 1)); then
    src=${raws[0]}
    read_raw_release "$src" >"$tmp/release" || die "cannot read $rel from $src"
else
    src=""
    [[ -f $dir/$rel && ! -L $dir/$rel ]] || die "$dir/$rel is missing (every sysext needs its extension-release file)"
    cp "$dir/$rel" "$tmp/release"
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
    if [[ -x $verifier ]]; then
        "$verifier" --name "$name" --level "$level" --arch "$arch" "$src" >&2 ||
            die "scripts/sysext/verify.sh refused $src"
    fi
    cp "$src" "$out/$asset"
else
    [[ -f $builder && -f $verifier ]] ||
        die "scripts/sysext/build.sh and scripts/sysext/verify.sh are missing; merge PR #29 first (root-tree packing requires its DDI packer)"
    "$builder" --tree "$dir" --arch "$arch" --output "$out" "$name" >&2
    [[ -f $out/$asset ]] || die "scripts/sysext/build.sh did not produce $out/$asset"
fi
sum=$(sha256sum "$out/$asset" | awk '{print $1}')
echo "$sum  $asset" >"$out/$asset.sha256"
echo "file=$out/$asset"
echo "level=$level"
echo "sha256=$sum"
