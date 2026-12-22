#!/usr/bin/env bash
# Build the job matrix of sysext.yml from scripts/ci/sysexts.json.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   sysext-matrix.sh [--file FILE] [--root DIR] [--only NAME]
#
# --root is the checkout that holds elements/ (default: the repository).
# An entry whose elements/<element> file does not exist is skipped and listed
# in `skipped`, so the workflow can land before the sysext elements do.
#
# Output (KEY=VALUE, fit for $GITHUB_OUTPUT):
#   matrix={"include":[{"name":..,"element":..,"arch":..,"vm_test":true|false}]}
#   vm_matrix={"include":[...]}   the entries with vm_test true
#   count=<number of jobs>
#   skipped=<names without an element>
# vm_test is true for x86_64 only: GitHub-hosted arm64 runners do not offer KVM.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
file=$here/sysexts.json root=$here/../.. only=""
while (($#)); do
    case $1 in
        --file) file=${2:?}; shift 2 ;;
        --root) root=${2:?}; shift 2 ;;
        --only) only=${2:?}; shift 2 ;;
        *) echo "sysext-matrix: unknown argument $1" >&2; exit 2 ;;
    esac
done

die() { echo "sysext-matrix: $*" >&2; exit 1; }
jq -e '.sysexts | type == "array"' "$file" >/dev/null || die "$file: .sysexts must be an array"

include='[]'
skipped=()
seen=" "
while IFS=$'\t' read -r name element arches; do
    [[ $name =~ ^keel-[a-z0-9]+(-[a-z0-9]+)*$ ]] || die "bad sysext name '$name' (want keel-<word>)"
    [[ $seen != *" $name "* ]] || die "duplicate sysext '$name'"
    seen+="$name "
    [[ $element =~ ^[A-Za-z0-9._/-]+\.bst$ && $element != *..* && $element != /* ]] || die "$name: bad element path '$element'"
    [[ -z $only || $only == "$name" ]] || continue
    if [[ ! -f $root/elements/$element ]]; then
        skipped+=("$name")
        continue
    fi
    for arch in $arches; do
        [[ $arch == x86_64 || $arch == aarch64 ]] || die "$name: unsupported arch '$arch'"
        include=$(jq -c --arg n "$name" --arg e "$element" --arg a "$arch" \
            '. + [{name: $n, element: $e, arch: $a, vm_test: ($a == "x86_64")}]' <<<"$include")
    done
done < <(jq -r '.arches as $all | .sysexts[] | [.name, .element, ((.arches // $all) | join(" "))] | @tsv' "$file")

echo "matrix=$(jq -c '{include: .}' <<<"$include")"
echo "vm_matrix=$(jq -c '{include: map(select(.vm_test))}' <<<"$include")"
echo "count=$(jq 'length' <<<"$include")"
echo "skipped=${skipped[*]:-}"
