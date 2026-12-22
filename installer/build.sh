#!/usr/bin/env bash
# Build Keel installer artifacts: a qcow2 test disk and an installer ISO.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   installer/build.sh qcow2 --user NAME --ssh-key-file FILE [options]
#   installer/build.sh iso   [options]
#
# Needs root for qcow2 (loop devices, privileged podman). No secrets are read
# from the environment; credentials come from files.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/provision.sh
. "$here/lib/provision.sh"
# shellcheck source=config/defaults.env
. "$here/config/defaults.env"

usage() {
    cat >&2 <<USAGE
Usage: build.sh {qcow2|iso} [options]
  --image REF              image to install (default: ${KEEL_IMAGE:-$KEEL_IMAGE_DEFAULT})
  --fs xfs|btrfs           root filesystem (default: $KEEL_FS_DEFAULT)
  --out DIR                output directory (default: ./out)
  --size SIZE              qcow2 virtual size (default: $KEEL_DISK_SIZE_DEFAULT)
  --user NAME              first user (qcow2 only, required)
  --ssh-key-file FILE      SSH public key for the first user
  --password-hash-file F   crypt(3) hash file for the first user
  --groups LIST            supplementary groups (default: $KEEL_USER_GROUPS_DEFAULT)
  --with-firstboot         layer installer/firstboot onto the image first
USAGE
    exit 2
}

[[ $# -ge 1 ]] || usage
target=$1; shift
image=${KEEL_IMAGE:-$KEEL_IMAGE_DEFAULT} fs=$KEEL_FS_DEFAULT out=./out size=$KEEL_DISK_SIZE_DEFAULT
user="" keyf="" hashf="" groups=$KEEL_USER_GROUPS_DEFAULT firstboot=0
while (($#)); do
    case $1 in
        --image) image=${2:?}; shift 2 ;;
        --fs) fs=${2:?}; shift 2 ;;
        --out) out=${2:?}; shift 2 ;;
        --size) size=${2:?}; shift 2 ;;
        --user) user=${2:?}; shift 2 ;;
        --ssh-key-file) keyf=${2:?}; shift 2 ;;
        --password-hash-file) hashf=${2:?}; shift 2 ;;
        --groups) groups=${2:?}; shift 2 ;;
        --with-firstboot) firstboot=1; shift ;;
        -h | --help) usage ;;
        *) keel_msg "unknown argument: $1"; usage ;;
    esac
done
keel_validate_fs "$fs"
mkdir -p "$out"
out=$(cd "$out" && pwd)

if ((firstboot)); then
    layered=localhost/keel-installer-layer:local
    keel_msg "layering first-user service onto $image"
    podman build -t "$layered" --build-arg "KEEL_IMAGE=$image" "$here/firstboot"
    image=$layered
fi

build_qcow2() {
    [[ $EUID -eq 0 ]] || keel_die "qcow2 build must run as root"
    [[ -n $user ]] || keel_die "--user is required for qcow2"
    keel_validate_user "$user"
    keel_validate_groups "$groups"
    [[ -z $keyf ]] || keel_validate_key_file "$keyf"
    [[ -z $hashf ]] || keel_validate_hash_file "$hashf"
    [[ -n $keyf || -n $hashf ]] || keel_die "give --ssh-key-file or --password-hash-file"
    for c in podman qemu-img losetup truncate; do
        command -v "$c" >/dev/null || keel_die "missing tool: $c"
    done

    local raw="$out/keel-$fs.raw" qcow="$out/keel-$fs.qcow2" loop="" mnt=""
    cleanup() {
        [[ -z $mnt ]] || { mountpoint -q "$mnt" && umount "$mnt"; rmdir "$mnt" 2>/dev/null || true; }
        [[ -z $loop ]] || losetup -d "$loop" 2>/dev/null || true
    }
    trap cleanup EXIT

    rm -f "$raw" "$qcow"
    truncate -s "$size" "$raw"
    [[ $image == localhost/* ]] || podman pull "$image"
    keel_msg "installing $image into $raw ($fs)"
    podman run --rm --privileged --pid=host --security-opt label=type:unconfined_t \
        -v /dev:/dev -v /var/lib/containers:/var/lib/containers -v "$out":/output \
        "$image" bootc install to-disk --via-loopback --generic-image \
        --filesystem "$fs" "/output/$(basename "$raw")"

    loop=$(losetup --find --show --partscan "$raw")
    udevadm settle
    local rootpart
    rootpart=$(lsblk -nrpo NAME,PARTLABEL "$loop" | awk '$2=="root"{print $1}')
    [[ -n $rootpart ]] || keel_die "no 'root' partition found in $raw"
    mnt=$(mktemp -d)
    mount "$rootpart" "$mnt"
    local var
    var=$(keel_find_var "$mnt") || keel_die "no ostree stateroot in $raw"
    keel_write_first_user "$var" "$user" "$groups" "$hashf" "$keyf"
    cleanup; trap - EXIT; loop="" mnt=""

    qemu-img convert -f raw -O qcow2 -c "$raw" "$qcow"
    rm -f "$raw"
    keel_msg "wrote $qcow"
}

build_iso() {
    # Wraps osbuild's image-builder generic-iso. The ISO boots the Keel image
    # itself as a live system and carries it as the install payload; run
    # keel-install from that live system. See docs/installer.md for the
    # contract the image must meet.
    command -v image-builder >/dev/null || keel_die "missing tool: image-builder (https://github.com/osbuild/image-builder)"
    [[ -z $user && -z $keyf && -z $hashf ]] || keel_msg "note: user options are ignored for the ISO; keel-install asks at install time"
    ( cd "$out" && image-builder build generic-iso \
        --bootc-ref "$image" --bootc-installer-payload-ref "$image" --bootc-default-fs "$fs" )
    keel_msg "ISO written below $out"
}

case $target in
    qcow2) build_qcow2 ;;
    iso) build_iso ;;
    *) usage ;;
esac
