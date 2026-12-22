#!/usr/bin/env bash
# Usage: keel-nvidia-mok.sh DEFAULT_CERT.der CERT.der
# Queue a Secure Boot MOK enrollment for the NVIDIA kernel module signing key.
# The default path is defined once in 60-keel-system.just (nvidia_mok_key) and
# passed as both arguments by the recipe.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

[[ $# -eq 2 ]] || die "usage: keel-nvidia-mok.sh DEFAULT_CERT.der CERT.der"
default_cert="$1"
cert="$2"
[[ "${cert}" =~ ^/[A-Za-z0-9._/-]+\.der$ && "${cert}" != *..* ]] ||
    die "certificate must be an absolute path to a .der file"

need_root
command -v mokutil >/dev/null || die "mokutil is not installed"
real="$(root_path "${cert}")"
if [[ ! -r "${real}" ]]; then
    if [[ "${cert}" == "${default_cert}" ]]; then
        printf '%s\n' "This is not the NVIDIA image (keel-nvidia); nothing to enroll." >&2
    else
        die "certificate not found: ${cert}"
    fi
    exit 1
fi

sb="$(mokutil --sb-state 2>&1 || true)"
if ! grep -qi 'SecureBoot enabled' <<<"${sb}"; then
    info "Secure Boot is not enabled; no MOK enrollment is needed."
    exit 0
fi
key="$(mokutil --test-key "${real}" 2>&1 || true)"
if grep -qi 'already enrolled' <<<"${key}"; then
    info "key is already enrolled."
    exit 0
fi
info "You will be asked for a one-time password. Remember it: the blue MOK manager asks for it on next boot."
mokutil --import "${real}"
info "Reboot, choose 'Enroll MOK', then enter that password."
