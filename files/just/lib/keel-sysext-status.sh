#!/usr/bin/env bash
# Show host SYSEXT_LEVEL, merged extensions and Keel sysext files. No root needed.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

info "host SYSEXT_LEVEL: $(os_release_get SYSEXT_LEVEL)"
info "host VERSION_ID:   $(os_release_get VERSION_ID)"
info
systemd-sysext status || warn "systemd-sysext status failed"
info
info "Keel sysext files in /var/lib/extensions:"
found=0
for n in "${KEEL_SYSEXT_NAMES[@]}"; do
    f="$(ext_dir)/${n}.raw"
    if [[ -e "${f}" ]]; then
        found=1
        info "  ${n}: $(file_sha256 "${f}")"
    fi
done
[[ ${found} -eq 1 ]] || info "  (none)"
