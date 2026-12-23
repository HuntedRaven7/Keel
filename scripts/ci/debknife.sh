#!/usr/bin/env bash
# Prerequisites and live-ISO build for the standalone debknife installer.
# Licensed under Apache-2.0 (see repository LICENSE).
#
# Installation lives in https://github.com/HuntedRaven7/debknife (Apache-2.0,
# Debian 13 live ISO). Keel pins a debknife commit and generates an unattended
# preseed for its CI VM tests; no installer code lives in this repository.
#
#   debknife.sh check
#       Print available=true|false and reason=... (KEY=VALUE, fit for $GITHUB_OUTPUT).
#       Requires the QEMU/SSH/crypto tools, /dev/kvm and root or passwordless sudo
#       (debknife's iso/build.sh runs live-build as root).
#
#   debknife.sh iso IMAGE_REF KEY_PUB WORK_DIR
#       Fetch the pinned debknife commit into WORK_DIR/debknife, write an
#       unattended preseed to WORK_DIR/preseed.toml (mode 0600, runner-only),
#       build the live ISO as root and print its path.
#
# The SSH key pair and preseed credential (a random SHA-512 password hash; login
# uses the key) stay on the runner and are removed with WORK_DIR by the caller.
# Set DEBKNIFE_PULL_SECRET to a path inside the live ISO of a registry auth.json
# if IMAGE_REF needs credentials to pull; the public GHCR image needs none.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

# renovate: datasource=git-refs depName=HuntedRaven7/debknife
# Pinned debknife live ISO builder commit (update together with the preseed keys).
DEBKNIFE_COMMIT=2be736e35db935d7166c18d21973fd134c6d8858
DEBKNIFE_URL=https://github.com/HuntedRaven7/debknife.git
DEBKNIFE_USER=${DEBKNIFE_USER:-keel-ci}
DEBKNIFE_HOSTNAME=${DEBKNIFE_HOSTNAME:-keel-ci-vm}
DEBKNIFE_KVM=${DEBKNIFE_KVM:-/dev/kvm}

check() {
    local reason="" tool
    for tool in qemu-system-x86_64 qemu-img ssh ssh-keygen openssl curl git; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            reason="missing required tool: $tool"
            break
        fi
    done
    if [[ -z $reason && ! -r $DEBKNIFE_KVM ]]; then
        reason="$DEBKNIFE_KVM is not readable (KVM is required)"
    elif [[ -z $reason && ! -w $DEBKNIFE_KVM ]]; then
        reason="$DEBKNIFE_KVM is not writable (KVM is required)"
    fi
    if [[ -z $reason ]] && (( EUID != 0 )); then
        if ! command -v sudo >/dev/null 2>&1 || ! sudo -n true 2>/dev/null; then
            reason="root or passwordless sudo is required for debknife's live-build"
        fi
    fi
    if [[ -z $reason ]]; then
        echo "available=true"
        echo "reason="
    else
        echo "available=false"
        echo "reason=$reason"
    fi
}

iso() {
    local image=${1:?usage: debknife.sh iso IMAGE_REF KEY_PUB WORK_DIR}
    local key_pub=${2:?usage: debknife.sh iso IMAGE_REF KEY_PUB WORK_DIR}
    local work=${3:?usage: debknife.sh iso IMAGE_REF KEY_PUB WORK_DIR}
    [[ -f $key_pub ]] || { echo "debknife.sh: no such public key: $key_pub" >&2; exit 2; }
    [[ -d $work ]] || { echo "debknife.sh: no such work directory: $work" >&2; exit 2; }

    local debknife_dir="$work/debknife"
    local preseed="$work/preseed.toml"
    local pubkey password_hash built

    echo "==> Fetching debknife at $DEBKNIFE_COMMIT" >&2
    git init -q "$debknife_dir"
    git -C "$debknife_dir" remote add origin "$DEBKNIFE_URL"
    git -C "$debknife_dir" fetch -q --depth 1 origin "$DEBKNIFE_COMMIT"
    git -C "$debknife_dir" checkout -q FETCH_HEAD
    [[ $(git -C "$debknife_dir" rev-parse HEAD) == "$DEBKNIFE_COMMIT" ]] || {
        echo "debknife.sh: checkout did not match pinned commit $DEBKNIFE_COMMIT" >&2
        exit 1
    }

    pubkey=$(<"$key_pub")
    # SSH key login is used; the hash is a throwaway CI-only credential.
    password_hash=$(openssl passwd -6 -stdin <<<"$(openssl rand -base64 24)")
    (umask 077
    cat > "$preseed" <<EOF
image = "$image"
target_imgref = "$image"
disk = "/dev/vda"
auto_install = true
acknowledge_destructive = true
reboot = true
hostname = "$DEBKNIFE_HOSTNAME"
username = "$DEBKNIFE_USER"
user_password_hash = "$password_hash"
root_ssh_keys = ["$pubkey"]
user_ssh_keys = ["$pubkey"]
user_groups = ["sudo", "wheel"]
EOF
    if [[ -n ${DEBKNIFE_PULL_SECRET:-} ]]; then
        printf 'pull_secret = "%s"\n' "$DEBKNIFE_PULL_SECRET" >> "$preseed"
    fi
    )
    chmod 600 "$preseed"

    echo "==> Building debknife live ISO for $image" >&2
    sudo env DEBKNIFE_CONFIG="$preseed" "$debknife_dir/iso/build.sh" >&2
    built=$(find "$debknife_dir/iso/build" -maxdepth 1 -name 'debknife-*.iso' \
        -printf '%T@ %p\n' | sort -nr | head -n 1 | cut -d' ' -f2-)
    [[ -f $built ]] || { echo "debknife.sh: live ISO not found in $debknife_dir/iso/build" >&2; exit 1; }
    echo "$built"
}

case ${1:-} in
    check) check ;;
    iso) shift; iso "$@" ;;
    *)
        echo "usage: debknife.sh check | iso IMAGE_REF KEY_PUB WORK_DIR" >&2
        exit 2
        ;;
esac
