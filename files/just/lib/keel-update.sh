#!/usr/bin/env bash
# Run uupd. If a new OS image is staged, stop and ask for a reboot; otherwise
# refresh the installed Keel sysexts.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

# bootc_reboot_pending: true when `bootc status --json` has a staged image that
# differs from the booted one. Without bootc or jq the check is skipped (warning).
bootc_reboot_pending() {
    local json
    command -v bootc >/dev/null && command -v jq >/dev/null || {
        warn "bootc or jq missing; cannot check for a staged image"
        return 1
    }
    json="$(bootc status --json)" || {
        warn "bootc status failed; cannot check for a staged image"
        return 1
    }
    jq -e '
        (.status.staged // null) as $s
        | (.status.booted // null) as $b
        | $s != null and
          (($s.image.imageDigest // "staged") != ($b.image.imageDigest // "booted"))
    ' <<<"${json}" >/dev/null
}

need_root
command -v uupd >/dev/null || die "uupd is not installed"
uupd

if bootc_reboot_pending; then
    info "A new OS image is staged. Reboot, then run \`ujust sysext-update\`."
    exit 0
fi
exec "${here}/keel-sysext-update.sh"
