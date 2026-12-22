#!/usr/bin/env bash
# Refresh every installed Keel sysext for the booted SYSEXT_LEVEL.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

need_root

failed=0
for n in "${KEEL_SYSEXT_NAMES[@]}"; do
    [[ -e "$(ext_dir)/${n}.raw" ]] || continue
    info "refreshing sysext ${n}"
    set +e
    (install_sysext "${n}")
    rc=$?
    set -e
    if [[ ${rc} -ne 0 ]]; then
        warn "sysext ${n} was not updated (no build for this level yet?)"
        failed=1
    fi
done
exit "${failed}"
