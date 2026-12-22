#!/usr/bin/env bash
# Usage: keel-sysext.sh install|remove NAME
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

[[ $# -eq 2 ]] || die "usage: keel-sysext.sh install|remove NAME"
case "$1" in
    install) install_sysext "$2" ;;
    remove) remove_sysext "$2" ;;
    *) die "unknown action '$1'" ;;
esac
