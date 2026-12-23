#!/usr/bin/env bash
# Pull a Keel bootc image and build a debknife live ISO that installs it.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   scripts/build-iso.sh [IMAGE_REF]
#
# Pulls IMAGE_REF with podman, fetches the pinned debknife checkout, writes a
# preseed config (interactive by default, unattended when KEEL_ISO_UNATTENDED=1),
# runs debknife's iso/build.sh as root, and copies the ISO plus .sha256 to ./out.
#
# Environment:
#   KEEL_ISO_IMAGE              default image ref (ghcr.io/huntedraven7/keel:testing)
#   KEEL_ISO_OUT                output directory (default: ./out)
#   DEBKNIFE_REPO               debknife git URL
#   DEBKNIFE_COMMIT             pinned debknife commit (Renovate-friendly)
#   KEEL_ISO_TARGET_IMGREF      bootc upgrade origin (default: IMAGE_REF)
#   KEEL_ISO_SKIP_PULL=1        skip `podman pull` (image is already local)
#   KEEL_ISO_OFFLINE_IMAGE      OCI layout dir baked into the ISO; forces offline=true
#   KEEL_ISO_UNATTENDED=1       write an unattended preseed; requires KEEL_ISO_DISK
#   KEEL_ISO_DISK               target disk for unattended installs (e.g. /dev/vda)
#   KEEL_ISO_HOSTNAME           hostname (default: keel)
#   KEEL_ISO_USER               non-root user name (default: keel)
#   KEEL_ISO_ROOT_SSH_KEY_FILE  root SSH public key file
#   KEEL_ISO_SSH_KEY_FILE       non-root user SSH public key file
#   KEEL_ISO_PASSWORD_HASH_FILE single-line crypt(3) hash file for KEEL_ISO_USER
#   KEEL_ISO_PULL_SECRET        registry auth JSON string (for a private image)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

image=${1:-${KEEL_ISO_IMAGE:-ghcr.io/huntedraven7/keel:testing}}
out=${KEEL_ISO_OUT:-./out}
repo=${DEBKNIFE_REPO:-https://github.com/HuntedRaven7/debknife.git}
commit=${DEBKNIFE_COMMIT:-2be736e35db935d7166c18d21973fd134c6d8858}
target=${KEEL_ISO_TARGET_IMGREF:-$image}

die() { echo "build-iso: $*" >&2; exit 1; }
# Reject quotes, whitespace and shell metacharacters in values written to TOML.
toml_str() {
    [[ $1 =~ ^[A-Za-z0-9._:/@+=-]+$ ]] || die "unsafe TOML value '$1'"
    printf '%s' "$1"
}
toml_str "$image" >/dev/null
toml_str "$target" >/dev/null

if [[ ${KEEL_ISO_SKIP_PULL:-0} != 1 ]]; then
    command -v podman >/dev/null || die "podman is required to pull $image (or set KEEL_ISO_SKIP_PULL=1)"
    echo "==> pulling $image"
    podman pull "$image"
fi

cache=".cache/debknife/$commit"
if [[ ! -x "$cache/iso/build.sh" ]]; then
    command -v git >/dev/null || die "git is required to fetch debknife"
    echo "==> fetching debknife $commit"
    rm -rf "$cache"
    mkdir -p "$cache"
    git init -q "$cache"
    git -C "$cache" fetch -q --depth 1 "$repo" "$commit"
    git -C "$cache" checkout -q FETCH_HEAD
fi
[[ -x "$cache/iso/build.sh" ]] || die "debknife iso/build.sh not found in $cache"

offline=${KEEL_ISO_OFFLINE_IMAGE:-}
preseed=""
if [[ -z "$offline" ]]; then
    unattended=${KEEL_ISO_UNATTENDED:-0}
    [[ $unattended == 0 || $unattended == 1 ]] || die "KEEL_ISO_UNATTENDED must be 0 or 1"
    hostname=${KEEL_ISO_HOSTNAME:-keel}
    user=${KEEL_ISO_USER:-keel}
    toml_str "$hostname" >/dev/null
    toml_str "$user" >/dev/null
    disk=""
    if [[ $unattended == 1 ]]; then
        disk=${KEEL_ISO_DISK:?KEEL_ISO_UNATTENDED=1 needs KEEL_ISO_DISK (e.g. /dev/vda)}
        toml_str "$disk" >/dev/null
        [[ -n ${KEEL_ISO_ROOT_SSH_KEY_FILE:-} || -n ${KEEL_ISO_SSH_KEY_FILE:-} || -n ${KEEL_ISO_PASSWORD_HASH_FILE:-} ]] ||
            die "unattended installs need credentials (KEEL_ISO_ROOT_SSH_KEY_FILE, KEEL_ISO_SSH_KEY_FILE or KEEL_ISO_PASSWORD_HASH_FILE)"
    fi
    preseed=$(mktemp)
    trap 'rm -f "$preseed"' EXIT
    {
        printf 'image = "%s"\n' "$(toml_str "$image")"
        printf 'target_imgref = "%s"\n' "$(toml_str "$target")"
        if [[ $unattended == 1 ]]; then
            printf 'auto_install = true\nacknowledge_destructive = true\nreboot = true\n'
            printf 'disk = "%s"\n' "$(toml_str "$disk")"
        fi
        printf 'hostname = "%s"\n' "$(toml_str "$hostname")"
        printf 'username = "%s"\n' "$(toml_str "$user")"
        printf 'user_groups = ["sudo", "wheel"]\n'
        if [[ -n ${KEEL_ISO_ROOT_SSH_KEY_FILE:-} ]]; then
            [[ -r $KEEL_ISO_ROOT_SSH_KEY_FILE ]] || die "cannot read $KEEL_ISO_ROOT_SSH_KEY_FILE"
            keys=$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' "$KEEL_ISO_ROOT_SSH_KEY_FILE" | grep -v '^[[:space:]]*$' | paste -sd, -)
            [[ -n $keys ]] || die "no keys in $KEEL_ISO_ROOT_SSH_KEY_FILE"
            printf 'root_ssh_keys = ["%s"]\n' "$keys"
        fi
        if [[ -n ${KEEL_ISO_SSH_KEY_FILE:-} ]]; then
            [[ -r $KEEL_ISO_SSH_KEY_FILE ]] || die "cannot read $KEEL_ISO_SSH_KEY_FILE"
            keys=$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' "$KEEL_ISO_SSH_KEY_FILE" | grep -v '^[[:space:]]*$' | paste -sd, -)
            [[ -n $keys ]] || die "no keys in $KEEL_ISO_SSH_KEY_FILE"
            printf 'user_ssh_keys = ["%s"]\n' "$keys"
        fi
        if [[ -n ${KEEL_ISO_PASSWORD_HASH_FILE:-} ]]; then
            [[ -r $KEEL_ISO_PASSWORD_HASH_FILE ]] || die "cannot read $KEEL_ISO_PASSWORD_HASH_FILE"
            hash=$(head -n1 "$KEEL_ISO_PASSWORD_HASH_FILE")
            [[ $hash =~ ^\$[0-9a-z]+(\$[^\$:[:space:]]+)?\$[^\$:[:space:]]+\$[^\$:[:space:]]+$ ]] ||
                die "password hash file does not contain a single crypt(3) hash"
            printf 'user_password_hash = "%s"\n' "$hash"
        fi
        if [[ -n ${KEEL_ISO_PULL_SECRET:-} ]]; then
            printf "pull_secret = '%s'\n" "$(printf '%s' "$KEEL_ISO_PULL_SECRET" | sed "s/'/'\\\\''/g")"
        fi
    } >"$preseed"
    chmod 0600 "$preseed"
fi

echo "==> building debknife live ISO (root required; needs live-build and debootstrap)"
env_args=(DEBKNIFE_IMAGE="$(toml_str "$image")")
if [[ -n "$offline" ]]; then
    [[ -d "$offline" ]] || die "offline OCI layout not found: $offline"
    env_args+=(DEBKNIFE_OFFLINE_IMAGE="$offline")
else
    env_args+=(DEBKNIFE_CONFIG="$preseed")
fi
sudo env "${env_args[@]}" "$PWD/$cache/iso/build.sh"

iso=$(find "$cache/iso/build" -maxdepth 1 -name 'debknife-*.iso' -printf '%T@ %p\n' | sort -nr | head -1 | cut -d' ' -f2-)
[[ -n $iso && -f $iso ]] || die "debknife did not produce an ISO in $cache/iso/build"
[[ -f "$iso.sha256" ]] || die "debknife did not produce $iso.sha256"
(cd "$(dirname "$iso")" && sha256sum -c --quiet "$(basename "$iso").sha256")
mkdir -p "$out"
cp -- "$iso" "$iso.sha256" "$out/"
echo "==> wrote $out/$(basename "$iso") and its .sha256"
