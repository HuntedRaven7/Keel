#!/usr/bin/env bash
# Tests for debknife.sh check (with stubbed tools, no root operations).
# Usage: scripts/ci/test-debknife.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
bin="$tmp/bin"; mkdir -p "$bin"
for tool in qemu-system-x86_64 qemu-img ssh ssh-keygen openssl curl git sudo; do
    printf '#!/bin/sh\nexit 0\n' >"$bin/$tool"
    chmod +x "$bin/$tool"
done
# Isolate the check invocation to the stub directory: provide bash/env/dirname
# stubs so the script's shebang and repo-root cd work without any real tools.
ln -s /usr/bin/bash "$bin/bash"
printf '#!/bin/sh\nexec "$@"\n' >"$bin/env"
chmod +x "$bin/env"
cat >"$bin/dirname" <<'EOF'
#!/bin/sh
p=${1%/*}
[ "$p" = "$1" ] && p=.
echo "$p"
EOF
chmod +x "$bin/dirname"
: >"$tmp/kvm"
export PATH="$bin:$PATH"
export DEBKNIFE_KVM="$tmp/kvm"

fail=0
check() { # name expected_available expected_reason_substring [script]
    local script=${4:-debknife.sh} got avail reason
    got=$(PATH="$bin" "$here/$script" check)
    avail=$(sed -n 's/^available=//p' <<<"$got")
    reason=$(sed -n 's/^reason=//p' <<<"$got")
    if [[ $avail == "$2" && $reason == *"$3"* ]]; then
        echo "ok   $1"
    else
        echo "FAIL $1: got '$got', want available=$2 reason containing '$3'"
        fail=1
    fi
}

check "all prerequisites present" true ""
# live-build's lb/debootstrap are installed by the workflow after check, and
# check must not depend on an installer/ directory or a preseed file.
check "check does not require live-build or installer files" true ""

rm "$bin/qemu-system-x86_64"
check "missing qemu-system-x86_64" false "missing required tool: qemu-system-x86_64"
printf '#!/bin/sh\nexit 0\n' >"$bin/qemu-system-x86_64"; chmod +x "$bin/qemu-system-x86_64"

DEBKNIFE_KVM="$tmp/no-kvm" check "missing /dev/kvm" false "KVM is required"

if (( EUID != 0 )); then
    printf '#!/bin/sh\nexit 1\n' >"$bin/sudo"; chmod +x "$bin/sudo"
    check "no passwordless sudo" false "passwordless sudo"
    printf '#!/bin/sh\nexit 0\n' >"$bin/sudo"; chmod +x "$bin/sudo"
else
    echo "skip passwordless sudo check (running as root)"
fi

check "smoke-vm.sh check delegates to debknife.sh check" true "" smoke-vm.sh
exit "$fail"
