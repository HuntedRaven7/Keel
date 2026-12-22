#!/usr/bin/env bash
# Build a Keel sysext image from a BuildStream element.
#
# Usage: build.sh [--arch x86_64|aarch64] [--output DIR] [--tree DIR] [--build] NAME
#   NAME      keel-docker | keel-tailscale | keel-netbird | keel-k3s | keel-kubeadm  (elements/sysext/NAME.bst)
#   --tree    use an artifact tree you already checked out (skips bst)
#   --build   run `bst build` on the element first
#   --output  where the image goes (default: .build-out/sysext)
#
# Output, in --output: <name>-<level>-<arch>.raw and <name>-<level>-<arch>.raw.sha256
# (content "<hex>  <image>"), for example keel-docker-26.08-x86_64.raw. This is the
# naming `ujust` downloads (docs/ujust.md on PR #25): release tag
# sysext-<level>, installed as /var/lib/extensions/<name>.raw. NAME already
# includes the keel- prefix (keel-docker, keel-tailscale, keel-netbird,
# keel-k3s or keel-kubeadm), because systemd-sysext needs
# extension-release.<name> to match the image file name. <level> is the
# SYSEXT_LEVEL that the element wrote into extension-release.<name>; <arch> is
# uname -m style.
#
# Environment:
#   BST             how to run BuildStream (default: bst). `BST="just bst"` runs it in
#                   the bst2 container; then --output and the default tree stay under
#                   the repository, which that recipe mounts.
#   SOURCE_DATE_EPOCH  timestamp inside the image (default 0, so the same inputs give
#                   the same image and sha256)
#   VERITY_KEY, VERITY_CERT  PEM files. When both are set the dm-verity root hash is
#                   signed (systemd-repart --make-ddi=sysext). The hosts must trust the
#                   certificate (/usr/lib/verity.d/), which Keel does not ship yet, so
#                   the default is an unsigned image. Never keep the key in the repository.
#                   Signing is a later step (ADR 0008, issue #33); these two variables
#                   are only the hook for it.
#
# Needs: systemd-repart (>= 256, tested with 262), mkfs.erofs (erofs-utils with
# zstd), sha256sum. No root: systemd-repart --offline=yes.
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
here="${root}/scripts/sysext"

arch="$(uname -m)"
output=".build-out/sysext"
tree=""
do_build=0
name=""

usage() {
    sed -n '2,/^set -euo/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch) arch="${2:?--arch needs a value}"; shift 2 ;;
        --output) output="${2:?--output needs a value}"; shift 2 ;;
        --tree) tree="${2:?--tree needs a value}"; shift 2 ;;
        --build) do_build=1; shift ;;
        -h | --help) usage; exit 0 ;;
        -*) echo "build.sh: unknown option '$1'" >&2; exit 2 ;;
        *)
            [[ -z "${name}" ]] || { echo "build.sh: one sysext name only" >&2; exit 2; }
            name="$1"; shift ;;
    esac
done
[[ -n "${name}" ]] || { usage >&2; exit 2; }

case "${name}" in
    keel-docker | keel-tailscale | keel-netbird | keel-k3s | keel-kubeadm) ;;
    *) echo "build.sh: unknown sysext '${name}' (keel-docker, keel-tailscale, keel-netbird, keel-k3s, keel-kubeadm; the keel- prefix is required)" >&2; exit 2 ;;
esac
case "${arch}" in
    x86_64) repart_arch=x86-64 ;;
    aarch64) repart_arch=arm64 ;;
    *) echo "build.sh: unsupported architecture '${arch}'" >&2; exit 2 ;;
esac

element="sysext/${name}.bst"

cd "${root}"
if [[ -z "${tree}" ]]; then
    tree=".build-out/sysext-tree/${name}-${arch}"
    read -r -a bst <<<"${BST:-bst}"  # may be several words, such as "just bst"
    if [[ "${do_build}" -eq 1 ]]; then
        "${bst[@]}" --no-interactive -o arch "${arch}" build "${element}"
    fi
    rm -rf -- "${tree}"
    mkdir -p -- "$(dirname -- "${tree}")"
    "${bst[@]}" --no-interactive -o arch "${arch}" artifact checkout --directory "${tree}" "${element}"
fi
[[ -d "${tree}" ]] || { echo "build.sh: ${tree} is not a directory" >&2; exit 1; }

# Check the tree before packing it, and read the level and version from it.
"${here}/verify.sh" --name "${name}" --arch "${arch}" "${tree}" >&2

release="${tree}/usr/lib/extension-release.d/extension-release.${name}"
level="$(sed -n 's/^SYSEXT_LEVEL=//p' "${release}" | head -n1)"
version="$(sed -n 's/^SYSEXT_VERSION_ID=//p' "${release}" | head -n1)"
[[ -n "${level}" && -n "${version}" ]] || { echo "build.sh: ${release} lacks SYSEXT_LEVEL or SYSEXT_VERSION_ID" >&2; exit 1; }

mkdir -p -- "${output}"
image="${name}-${level}-${arch}.raw"
out="${output}/${image}"
rm -f -- "${out}" "${out}.sha256"

# A fixed seed makes the partition and verity UUIDs, and so the image, depend on
# the inputs only.
hash="$(printf 'keel-sysext:%s:%s:%s:%s' "${name}" "${level}" "${arch}" "${version}" | sha256sum | cut -c1-32)"
seed="${hash:0:8}-${hash:8:4}-${hash:12:4}-${hash:16:4}-${hash:20:12}"

export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-0}"
# --all-root: files are owned by root whoever ran the build. Same options as Dakota.
export SYSTEMD_REPART_MKFS_OPTIONS_EROFS="--all-root -zzstd,level=7 -C65536"

repart=(systemd-repart --offline=yes --no-pager --empty=create --size=auto
    --architecture="${repart_arch}" --seed="${seed}" --copy-source="${tree}")
if [[ -n "${VERITY_KEY:-}" || -n "${VERITY_CERT:-}" ]]; then
    [[ -n "${VERITY_KEY:-}" && -n "${VERITY_CERT:-}" ]] || { echo "build.sh: set both VERITY_KEY and VERITY_CERT" >&2; exit 2; }
    repart+=(--make-ddi=sysext --private-key="${VERITY_KEY}" --certificate="${VERITY_CERT}")
else
    repart+=(--definitions="${here}/repart.d")
fi
"${repart[@]}" "${out}" >&2

(cd -- "${output}" && sha256sum -- "${image}" >"${image}.sha256")

"${here}/verify.sh" --name "${name}" --arch "${arch}" --level "${level}" "${out}" >&2
echo "${out}"
