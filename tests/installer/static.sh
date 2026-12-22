#!/usr/bin/env bash
# Static checks for the Keel installer. No root, network or KVM needed.
# Licensed under Apache-2.0 (see repository LICENSE).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

fail=0
err() { echo "FAIL: $*" >&2; fail=1; }

mapfile -t scripts < <(git ls-files 'installer/*.sh' 'installer/bin/*' 'installer/lib/*.sh' 'installer/firstboot/keel-first-user' 'tests/installer/*.sh' 2>/dev/null || true)
((${#scripts[@]})) || mapfile -t scripts < <(find installer tests/installer -type f \( -name '*.sh' -o -path '*/bin/*' -o -name keel-first-user \))

for s in "${scripts[@]}"; do bash -n "$s" || err "syntax: $s"; done
echo "ok: bash -n on ${#scripts[@]} scripts"

if command -v shellcheck >/dev/null; then
    if shellcheck -x -P SCRIPTDIR "${scripts[@]}"; then echo "ok: shellcheck"; else err "shellcheck"; fi
else
    echo "note: shellcheck not installed, skipped"
fi

python3 - <<'PY' || fail=1
import json, sys
d = json.load(open("installer/config/disk-layout.json"))
ok = d["default_filesystem"] == "xfs" and set(d["allowed_filesystems"]) == {"xfs", "btrfs"}
env = dict(l.split("#")[0].strip().split("=", 1) for l in open("installer/config/defaults.env") if "=" in l and not l.startswith("#"))
ok = ok and env["KEEL_FS_DEFAULT"] == "xfs" and env["KEEL_IMAGE_DEFAULT"] == "ghcr.io/huntedraven7/keel:testing"
sys.exit(0 if ok else (print("FAIL: defaults must be xfs and ghcr.io/huntedraven7/keel:testing", file=sys.stderr) or 1))
PY
echo "ok: config defaults"


# Secrets hygiene: no plaintext-password option, no xtrace, no password echo.
# shellcheck disable=SC2016
if grep -nE -- '--password([ =]|$)|set -[a-z]*x|echo .*\$p[12]' installer/build.sh installer/bin/keel-install installer/lib/provision.sh; then
    err "possible plaintext password handling or xtrace"
fi
echo "ok: no plaintext password options"

if [[ -f .github/workflows/lint-installer.yml ]]; then
    if command -v yq >/dev/null; then
        yq '.' .github/workflows/lint-installer.yml >/dev/null || err "workflow YAML"
    elif python3 -c 'import yaml' 2>/dev/null; then
        python3 -c 'import yaml,sys; yaml.safe_load(open(".github/workflows/lint-installer.yml"))' || err "workflow YAML"
    fi
    if grep -E '^\s*-?\s*uses:' .github/workflows/lint-installer.yml | grep -vE '@[0-9a-f]{40}( |$)'; then
        err "workflow action not pinned by full SHA"
    fi
    echo "ok: workflow parses and actions are SHA-pinned"
fi

# Smoke script must skip cleanly with no arguments.
tests/installer/smoke-qcow2.sh >/dev/null || err "smoke script did not skip cleanly"
echo "ok: smoke script skips cleanly"

exit "$fail"
