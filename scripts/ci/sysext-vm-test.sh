#!/usr/bin/env bash
# Boot a Keel VM and test one sysext in it (issue #21).
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   sysext-vm-test.sh NAME RAW IMAGE_REF
#
# 1. builds a qcow2 of IMAGE_REF with the installer (PR #26, issue #10) and
#    boots it under QEMU/KVM, as tests/installer/smoke-qcow2.sh does;
# 2. checks that RAW carries the host's SYSEXT_LEVEL;
# 3. copies RAW to /var/lib/extensions/NAME.raw, runs `systemd-sysext merge`
#    and checks that the extension is merged, then `unmerge` and checks that it
#    is gone;
# 4. gives the host another SYSEXT_LEVEL in /etc/os-release, merges again and
#    checks that the extension is NOT merged (a mismatch is refused);
# 5. when files/just/lib/keel-common.sh exists (PR #25), also runs its
#    check_level on the extension for both levels: it must accept the matching
#    one and refuse the other.
#
# KEEL_INSTALLER_EXTRA_ARGS adds flags to `installer/build.sh qcow2`; empty by
# default because the base image ships keel-first-user (PR #27). Set it to
# --with-firstboot to test an image that lacks it.
#
# Skips (exit 0, "SKIP: ...") when the installer, /dev/kvm or qemu is missing,
# unless KEEL_SYSEXT_TEST_REQUIRED=1. Needs sudo, podman, qemu-img, ssh, jq.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

name=${1:?usage: sysext-vm-test.sh NAME RAW IMAGE_REF}
raw=${2:?}
image=${3:?}
[[ $name =~ ^keel-[a-z0-9]+(-[a-z0-9]+)*$ ]] || { echo "bad name $name" >&2; exit 2; }
[[ -f $raw ]] || { echo "no such file: $raw" >&2; exit 2; }

skip() {
    echo "SKIP: $*"
    [[ ${KEEL_SYSEXT_TEST_REQUIRED:-0} != 1 ]] || { echo "FAIL: the test is required but cannot run" >&2; exit 1; }
    exit 0
}
[[ -x installer/build.sh ]] || skip "installer/build.sh is not in this checkout (installer not merged yet)"
qemu=$(command -v qemu-system-x86_64 || true)
[[ -n $qemu ]] || skip "qemu-system-x86_64 not found"
[[ -r /dev/kvm && -w /dev/kvm ]] || skip "/dev/kvm is not accessible"

work=$(mktemp -d)
pid=""
cleanup() {
    [[ -z $pid ]] || kill "$pid" 2>/dev/null || true
    sudo rm -rf "$work"
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; tail -n 20 "$work/serial.log" 2>/dev/null >&2 || true; exit 1; }
ok() { echo "ok: $*"; }

ssh-keygen -q -t ed25519 -N '' -C keel-ci -f "$work/key"
echo "==> building the qcow2 from $image"
# shellcheck disable=SC2206 # word splitting of the flag list is intended
extra=(${KEEL_INSTALLER_EXTRA_ARGS:-})
sudo installer/build.sh qcow2 --image "$image" --fs xfs --out "$work/out" \
    --user keel-ci --ssh-key-file "$work/key.pub" "${extra[@]}"
qemu-img create -q -f qcow2 -b "$work/out/keel-xfs.qcow2" -F qcow2 "$work/overlay.qcow2"

port=$((20000 + RANDOM % 20000))
"$qemu" -enable-kvm -cpu host -m 2048 -smp 2 -display none -serial "file:$work/serial.log" \
    -drive "file=$work/overlay.qcow2,if=virtio" \
    -netdev "user,id=n0,hostfwd=tcp:127.0.0.1:$port-:22" -device virtio-net-pci,netdev=n0 &
pid=$!

sshopts=(-i "$work/key" -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
vm() { ssh "${sshopts[@]}" -p "$port" keel-ci@127.0.0.1 "$@"; }
vmcp() { scp "${sshopts[@]}" -P "$port" "$1" "keel-ci@127.0.0.1:$2"; }

deadline=$((SECONDS + ${KEEL_SMOKE_TIMEOUT:-300}))
until vm true 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || fail "QEMU exited early"
    ((SECONDS < deadline)) || fail "no SSH login within the timeout"
    sleep 5
done
ok "booted, SSH login works"

# Names of the extensions that systemd-sysext reports as merged.
merged() {
    vm sudo -n systemd-sysext status --json=short |
        jq -r '.[] | (.extensions // []) | if type == "array" then .[] else empty end'
}
is_merged() { local m; m=$(merged); grep -qxF "$name" <<<"$m"; }

host_level=$(vm sed -n "'s/^SYSEXT_LEVEL=//p'" /etc/os-release | tr -d '"' | head -n 1)
[[ -n $host_level ]] || fail "the host has no SYSEXT_LEVEL in /etc/os-release"
# The image's own level, read from the file name <name>-<level>-<arch>.raw.
base=$(basename "$raw" .raw)
ext_level=${base#"$name"-}
ext_level=${ext_level%-*}
[[ $ext_level == "$host_level" ]] ||
    fail "sysext SYSEXT_LEVEL '$ext_level' differs from the host's '$host_level'; build the image and the sysext from the same commit"
ok "sysext and host agree on SYSEXT_LEVEL $host_level"

vmcp "$raw" "/tmp/$name.raw"
vm sudo -n install -D -m 0644 "/tmp/$name.raw" "/var/lib/extensions/$name.raw"

vm sudo -n systemd-sysext merge
is_merged || fail "$name is not merged after 'systemd-sysext merge'"
ok "merge: $name is merged"

vm sudo -n systemd-sysext unmerge
! is_merged || fail "$name is still merged after 'systemd-sysext unmerge'"
ok "unmerge: $name is gone"

# Mismatch: the host claims another level; the extension must be refused.
vm sudo -n bash -c "'cp -a /etc/os-release /root/os-release.orig && rm -f /etc/os-release && sed \"s/^SYSEXT_LEVEL=.*/SYSEXT_LEVEL=0.0-mismatch/\" /usr/lib/os-release > /etc/os-release'"
vm sudo -n systemd-sysext merge || true
if is_merged; then
    vm sudo -n systemd-sysext unmerge || true
    fail "$name merged although the host SYSEXT_LEVEL is 0.0-mismatch"
fi
ok "mismatch: $name is refused when the host SYSEXT_LEVEL differs"

# PR #25's own check, when present: accepts the right level, refuses the wrong one.
if [[ -f files/just/lib/keel-common.sh ]]; then
    vmcp files/just/lib/keel-common.sh /tmp/keel-common.sh
    probe="'. /tmp/keel-common.sh; check_level /var/lib/extensions/$name.raw $name \$1'"
    vm sudo -n bash -c "$probe _ $host_level" || fail "keel-common.sh check_level refused the matching level"
    if vm sudo -n bash -c "$probe _ 0.0-mismatch" >/dev/null 2>&1; then
        fail "keel-common.sh check_level accepted a mismatching level"
    fi
    ok "keel-common.sh check_level accepts the host level and refuses another"
else
    echo "note: files/just/lib/keel-common.sh not present (PR #25 not merged); skipped its check_level test"
fi

vm sudo -n bash -c "'rm -f /etc/os-release && mv /root/os-release.orig /etc/os-release; rm -f /var/lib/extensions/$name.raw; systemd-sysext refresh'" || true
echo "PASS"
