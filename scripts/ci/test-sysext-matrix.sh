#!/usr/bin/env bash
# Tests for sysext-matrix.sh and for scripts/ci/sysexts.json.
# Usage: scripts/ci/test-sysext-matrix.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# The committed file lists the names the sysext branches use.
want="keel-docker keel-k3s keel-kubeadm keel-netbird keel-tailscale"
got=$(jq -r '.sysexts[].name' "$here/sysexts.json" | sort | tr '\n' ' ' | sed 's/ $//')
[[ $got == "$want" ]] && ok "sysexts.json names" || bad "sysexts.json names: $got"

# The element paths are the real ones: elements/sysext/<name>.bst for every name.
bad_paths=$(jq -r '.sysexts[] | select(.element != "sysext/" + .name + ".bst") | .name' "$here/sysexts.json")
[[ -z $bad_paths ]] && ok "element paths are sysext/<name>.bst" || bad "element paths: $bad_paths"
# The old names are gone.
if jq -e '.sysexts[] | select(.name == "keel-kubernetes" or .name == "k3s" or .name == "kubernetes")' "$here/sysexts.json" >/dev/null; then bad "old sysext name still listed"; else ok "no keel-kubernetes"; fi

# With no elements present every entry is skipped and the matrix is empty.
out=$("$here/sysext-matrix.sh" --root "$tmp")
[[ $(sed -n 's/^count=//p' <<<"$out") == 0 ]] && ok "no elements, no jobs" || bad "no elements, no jobs: $out"

# Elements that exist expand to one job per arch; vm_test only on x86_64.
mkdir -p "$tmp/elements/sysext"
touch "$tmp/elements/sysext/keel-docker.bst" "$tmp/elements/sysext/keel-k3s.bst"
out=$("$here/sysext-matrix.sh" --root "$tmp")
[[ $(sed -n 's/^count=//p' <<<"$out") == 4 ]] && ok "two elements, two arches" || bad "count: $out"
m=$(sed -n 's/^matrix=//p' <<<"$out")
[[ $(jq -c '[.include[] | select(.arch == "aarch64") | .vm_test] | unique' <<<"$m") == '[false]' ]] && ok "no VM test on aarch64" || bad "vm_test aarch64"
[[ $(jq -c '[.include[] | select(.arch == "x86_64") | .vm_test] | unique' <<<"$m") == '[true]' ]] && ok "VM test on x86_64" || bad "vm_test x86_64"
[[ $(sed -n 's/^vm_matrix=//p' <<<"$out" | jq -c '[.include[] | .arch] | unique') == '["x86_64"]' ]] && ok "vm_matrix is x86_64 only" || bad "vm_matrix"
[[ $(sed -n 's/^skipped=//p' <<<"$out") == "keel-tailscale keel-netbird keel-kubeadm" ]] && ok "missing elements are listed" || bad "skipped: $out"

out=$("$here/sysext-matrix.sh" --root "$tmp" --only keel-k3s)
[[ $(sed -n 's/^count=//p' <<<"$out") == 2 ]] && ok "--only" || bad "--only: $out"

# Bad input is refused.
echo '{"arches":["x86_64"],"sysexts":[{"name":"docker","element":"a.bst"}]}' >"$tmp/bad1.json"
echo '{"arches":["x86_64"],"sysexts":[{"name":"keel-x","element":"../a.bst"}]}' >"$tmp/bad2.json"
echo '{"arches":["riscv"],"sysexts":[{"name":"keel-x","element":"a.bst"}]}' >"$tmp/bad3.json"
touch "$tmp/elements/a.bst"
for n in 1 2 3; do
    if "$here/sysext-matrix.sh" --root "$tmp" --file "$tmp/bad$n.json" >/dev/null 2>&1; then bad "bad$n accepted"; else ok "bad$n refused"; fi
done
exit "$fail"
