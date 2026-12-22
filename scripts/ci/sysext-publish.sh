#!/usr/bin/env bash
# Publish built sysexts to GitHub Releases, tag sysext-<level>.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   sysext-publish.sh DIST_DIR
#
# DIST_DIR holds <name>-<level>-<arch>.raw files and <asset>.sha256 beside them
# (sysext-pack.sh made them). For every level the script creates the release
# `sysext-<level>` when it does not exist (not marked latest, so it never
# becomes the "latest release" that users of the image see) and uploads the
# files. Re-running replaces assets of the same name. That is deliberate: a
# sysext rebuilt for the same level takes the place of the old one.
#
# Environment: GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA (target of a new tag).
# Needs `gh`, `jq`, `sha256sum`. The names come from scripts/ci/sysexts.json.
set -euo pipefail

dist=${1:?usage: sysext-publish.sh DIST_DIR}
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
die() { echo "sysext-publish: $*" >&2; exit 1; }
[[ -d $dist ]] || die "$dist is not a directory"
: "${GITHUB_REPOSITORY:?}" "${GITHUB_SHA:?}"

mapfile -t names < <(jq -r '.sysexts[].name' "$here/sysexts.json")
declare -A files=()
shopt -s nullglob
for raw in "$dist"/*.raw; do
    base=$(basename "$raw")
    level=""
    for n in "${names[@]}"; do
        if [[ $base =~ ^${n}-(.+)-(x86_64|aarch64)\.raw$ ]]; then level=${BASH_REMATCH[1]}; break; fi
    done
    [[ -n $level ]] || die "$base does not match <name>-<level>-<arch>.raw for a name in sysexts.json"
    [[ $level =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected level in $base"
    [[ -f $raw.sha256 ]] || die "$base has no .sha256"
    (cd "$dist" && sha256sum -c --quiet "$base.sha256") || die "$base does not match its .sha256"
    files[$level]+="$raw $raw.sha256 "
done
((${#files[@]} > 0)) || die "no sysext files in $dist"

for level in "${!files[@]}"; do
    tag=sysext-$level
    if ! gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
        gh release create "$tag" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --latest=false \
            --title "Sysexts for SYSEXT_LEVEL $level" \
            --notes "Keel systemd system extensions for hosts whose /etc/os-release has SYSEXT_LEVEL=$level. Install them with ujust; each file has a .sha256 beside it."
    fi
    # shellcheck disable=SC2086 # the list is file names without spaces
    gh release upload "$tag" --repo "$GITHUB_REPOSITORY" --clobber ${files[$level]}
    echo "published ${tag}: ${files[$level]}"
done
