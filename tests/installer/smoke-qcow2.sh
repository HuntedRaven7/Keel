#!/usr/bin/env bash
# Boot a Keel qcow2 under QEMU/KVM and check SSH login and the root filesystem.
# Usage: smoke-qcow2.sh IMAGE.qcow2 USER PRIVATE_KEY_OR_PUB [EXPECTED_FS]
# Skips (exit 0) when /dev/kvm or qemu is unavailable, unless KEEL_SMOKE_REQUIRED=1.
# Licensed under Apache-2.0 (see repository LICENSE).
set -euo pipefail

skip() {
    echo "SKIP: $*"
    [[ ${KEEL_SMOKE_REQUIRED:-0} != 1 ]] || { echo "FAIL: smoke test required but cannot run" >&2; exit 1; }
    exit 0
}

qcow=${1:-}; user=${2:-}; key=${3:-}; want_fs=${4:-xfs}
qemu=$(command -v qemu-system-x86_64 || true)
[[ -n $qemu ]] || skip "qemu-system-x86_64 not found"
[[ -r /dev/kvm && -w /dev/kvm ]] || skip "/dev/kvm not accessible"
[[ -n $qcow && -n $user && -n $key ]] || skip "usage: $0 IMAGE.qcow2 USER KEY [FS]"
[[ -f $qcow ]] || skip "image $qcow not found"
command -v ssh >/dev/null || skip "ssh client not found"
key=${key%.pub}   # accept either the private key or its .pub name
[[ -r $key ]] || skip "private key $key not readable"

port=${KEEL_SMOKE_PORT:-$((20000 + RANDOM % 20000))}
work=$(mktemp -d)
pid=""
cleanup() { [[ -z $pid ]] || kill "$pid" 2>/dev/null || true; rm -rf "$work"; }
trap cleanup EXIT

# Work on an overlay so the artifact stays pristine.
qemu-img create -q -f qcow2 -b "$(readlink -f "$qcow")" -F qcow2 "$work/overlay.qcow2"

"$qemu" -enable-kvm -cpu host -m 2048 -smp 2 -display none -serial "file:$work/serial.log" \
    -drive "file=$work/overlay.qcow2,if=virtio" \
    -netdev "user,id=n0,hostfwd=tcp:127.0.0.1:$port-:22" -device virtio-net-pci,netdev=n0 &
pid=$!

ssh_run() {
    ssh -i "$key" -p "$port" -o BatchMode=yes -o ConnectTimeout=5 \
        -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
        "$user@127.0.0.1" "$@"
}

deadline=$((SECONDS + ${KEEL_SMOKE_TIMEOUT:-300}))
until ssh_run true 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || { echo "FAIL: QEMU exited early" >&2; tail -n 30 "$work/serial.log" >&2; exit 1; }
    if ((SECONDS > deadline)); then
        echo "FAIL: no SSH login within timeout" >&2; tail -n 30 "$work/serial.log" >&2; exit 1
    fi
    sleep 5
done
echo "ok: SSH login as $user"

got=$(ssh_run findmnt -no FSTYPE /var)
[[ $got == "$want_fs" ]] || { echo "FAIL: /var is '$got', expected '$want_fs'" >&2; exit 1; }
echo "ok: /var filesystem is $got"
ssh_run bootc status >/dev/null && echo "ok: bootc status"
echo "PASS"
