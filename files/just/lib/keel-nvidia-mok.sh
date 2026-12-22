#!/usr/bin/env bash
# Usage: keel-nvidia-mok.sh [CERT.der]
# Queue a Secure Boot MOK enrollment for the NVIDIA kernel module signing key.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

# PLACEHOLDER key path. TODO(#7): the NVIDIA variant has not fixed one yet.
# The recipe passes its own placeholder; this default only covers direct calls.
cert="${1:-/PLACEHOLDER/keel-nvidia-signing-key.der}"
[[ "${cert}" =~ ^/[A-Za-z0-9._/-]+\.der$ && "${cert}" != *..* ]] ||
    die "certificate must be an absolute path to a .der file"

need_root
[[ "${cert}" != /PLACEHOLDER/* ]] || die "no signing key path is set yet (placeholder, see issue #7); pass the .der path: ujust nvidia-mok /path/key.der"
command -v mokutil >/dev/null || die "mokutil is not installed"
real="$(root_path "${cert}")"
[[ -r "${real}" ]] || die "certificate not found: ${cert}"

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
