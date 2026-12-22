#!/usr/bin/env bash
# Run uupd, then refresh every installed Keel sysext.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

need_root
command -v uupd >/dev/null || die "uupd is not installed"
uupd

failed=0
for n in "${KEEL_SYSEXT_NAMES[@]}"; do
    [[ -e "$(ext_dir)/${n}.raw" ]] || continue
    info "refreshing sysext ${n}"
    set +e
    (install_sysext "${n}")
    rc=$?
    set -e
    if [[ ${rc} -ne 0 ]]; then
        warn "sysext ${n} was not updated (a new OS level may need a reboot first)"
        failed=1
    fi
done
exit "${failed}"
