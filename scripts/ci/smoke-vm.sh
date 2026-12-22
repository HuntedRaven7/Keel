#!/usr/bin/env bash
# VM boot smoke test for a Keel image: build a qcow2 with the installer
# (PR #26, issue #10), boot it under QEMU/KVM and log in over SSH.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   smoke-vm.sh check            print available=true|false and reason=... (KEY=VALUE)
#   smoke-vm.sh run IMAGE_REF    build the qcow2 from IMAGE_REF and boot it; non-zero on failure
#
# `check` is true only when installer/build.sh and tests/installer/smoke-qcow2.sh
# exist in the checkout, so the workflow skips cleanly until the installer is
# merged. `run` needs root (sudo), podman, qemu-img, qemu-system-x86_64, ssh and
# an accessible /dev/kvm; the image must be pullable by root (podman login).
# KEEL_INSTALLER_EXTRA_ARGS adds flags to `installer/build.sh qcow2`. It is empty
# by default: the base image ships keel-first-user (PR #27), so --with-firstboot
# is not passed. Set it to --with-firstboot to test an image without it.
# The SSH key pair is generated per run and never leaves the runner.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

build=installer/build.sh
smoke=tests/installer/smoke-qcow2.sh

case ${1:-} in
    check)
        if [[ ! -x $build ]]; then
            echo "available=false"
            echo "reason=$build is not in this checkout (installer not merged yet)"
        elif [[ ! -x $smoke ]]; then
            echo "available=false"
            echo "reason=$smoke is not in this checkout"
        else
            echo "available=true"
            echo "reason="
        fi
        ;;
    run)
        image=${2:?usage: smoke-vm.sh run IMAGE_REF}
        work=$(mktemp -d)
        trap 'sudo rm -rf "$work"' EXIT
        ssh-keygen -q -t ed25519 -N '' -C keel-ci -f "$work/key"
        # shellcheck disable=SC2206 # word splitting of the flag list is intended
        extra=(${KEEL_INSTALLER_EXTRA_ARGS:-})
        sudo "./$build" qcow2 --image "$image" --fs xfs --out "$work/out" \
            --user keel-ci --ssh-key-file "$work/key.pub" "${extra[@]}"
        KEEL_SMOKE_REQUIRED=1 "./$smoke" "$work/out/keel-xfs.qcow2" keel-ci "$work/key" xfs
        ;;
    *)
        echo "usage: smoke-vm.sh check | run IMAGE_REF" >&2
        exit 2
        ;;
esac
