#!/usr/bin/env bash
# VM boot smoke test for a Keel image using the standalone debknife live ISO.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   smoke-vm.sh check            print available=true|false and reason=... (KEY=VALUE)
#   smoke-vm.sh run IMAGE_REF    install IMAGE_REF with a debknife ISO into a 20G
#                                qcow2, boot it under QEMU/KVM and verify over SSH
#
# `check` delegates to scripts/ci/debknife.sh check. `run` needs the tools and
# /dev/kvm that check verifies, plus root (sudo) for debknife's live-build, and
# an image pullable inside the live ISO (the GHCR package is public). The SSH key
# pair and preseed are generated per run and never leave the runner.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

case ${1:-} in
    check)
        exec "$here/debknife.sh" check
        ;;
    run)
        image=${2:?usage: smoke-vm.sh run IMAGE_REF}
        user=${DEBKNIFE_USER:-keel-ci}
        hostname=${DEBKNIFE_HOSTNAME:-keel-ci-vm}
        work=$(mktemp -d)
        chmod 700 "$work"
        cleanup() {
            if [[ -f $work/qemu.pid ]]; then
                kill "$(<"$work/qemu.pid")" 2>/dev/null || true
            fi
            sudo rm -rf "$work"
        }
        trap cleanup EXIT

        fail() { echo "FAIL: $*" >&2; tail -n 40 "$work/serial.log" 2>/dev/null >&2 || true; exit 1; }
        ok() { echo "ok: $*"; }

        ssh-keygen -q -t ed25519 -N '' -C keel-ci -f "$work/key"
        iso=$("$here/debknife.sh" iso "$image" "$work/key.pub" "$work")
        qemu-img create -q -f qcow2 "$work/disk.qcow2" 20G

        port=$((20000 + RANDOM % 20000))
        qemu=$(command -v qemu-system-x86_64)
        echo "==> Booting $iso (SSH localhost:$port)"
        "$qemu" -enable-kvm -cpu host -m 4096 -smp 2 \
            -cdrom "$iso" -drive "file=$work/disk.qcow2,if=virtio" \
            -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$port-:22" \
            -device virtio-net-pci,netdev=net0 \
            -boot once=d -display none -serial "file:$work/serial.log" \
            -daemonize -pidfile "$work/qemu.pid"

        sshopts=(-i "$work/key" -o BatchMode=yes -o ConnectTimeout=5 -o
            StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
        vm() { ssh "${sshopts[@]}" -p "$port" "${user}@127.0.0.1" "$@"; }

        deadline=$((SECONDS + ${KEEL_SMOKE_TIMEOUT:-900}))
        until vm true 2>/dev/null; do
            [[ -f $work/qemu.pid ]] || fail "QEMU did not start"
            kill -0 "$(<"$work/qemu.pid")" 2>/dev/null || fail "QEMU exited early"
            ((SECONDS < deadline)) || fail "no SSH login within the timeout"
            sleep 5
        done
        ok "booted, SSH login works as $user"

        status=$(vm bootc status)
        if [[ $image == *@* ]]; then
            repo=${image%%@*}
            digest=${image#*@}
            grep -Fq -- "$repo" <<<"$status" && grep -Fq -- "$digest" <<<"$status" ||
                fail "bootc status does not report $image"
        else
            grep -Fq -- "$image" <<<"$status" || fail "bootc status does not report $image"
        fi
        ok "bootc status reports $image"

        vm id "$user" >/dev/null || fail "user $user does not exist"
        ok "id $user succeeds"

        [[ $(vm hostname) == "$hostname" ]] || fail "hostname is not $hostname"
        ok "hostname is $hostname"

        root_fs=$(vm findmnt -n -o FSTYPE /)
        [[ -n $root_fs && $root_fs != tmpfs ]] || fail "no installed root filesystem"
        vm test -f /etc/os-release || fail "/etc/os-release missing on the installed root"
        ok "root filesystem is $root_fs"

        echo "PASS"
        ;;
    *)
        echo "usage: smoke-vm.sh check | run IMAGE_REF" >&2
        exit 2
        ;;
esac
