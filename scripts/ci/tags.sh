#!/usr/bin/env bash
# Compute the image tags for one build of the Keel image.
# Licensed under Apache-2.0 (see repository LICENSE).
#
#   tags.sh --channel testing|stable [--image REF] [--date YYYYMMDD] [--existing-tags FILE]
#
# Tags (docs/ci-pipeline.md):
#   testing branch: :testing and :testing-YYYYMMDD, or :testing-YYYYMMDD.N when
#                   that day's tag exists (N = highest existing + 1, from 1)
#   stable branch:  :stable  and :stable-YYYYMMDD,  with the same .N rule
# A dated tag is never moved: a second build on the same day gets a new .N.
#
# The existing tags come from --existing-tags FILE (one tag per line; tests use
# this) or from `skopeo list-tags` on --image, authenticated with
# REGISTRY_USER and REGISTRY_TOKEN when both are set. A repository that does
# not exist yet counts as having no tags.
#
# Output (stdout, KEY=VALUE, also fit for $GITHUB_OUTPUT):
#   default_tag=testing
#   dated_tag=testing-20260514.1
#   version=20260514.1          (goes to os-release VERSION_ID and the version label)
#   tags=testing testing-20260514.1
set -euo pipefail

die() { echo "tags.sh: $*" >&2; exit 2; }

channel="" image="" date_utc="" existing_file=""
while (($#)); do
    case $1 in
        --channel) channel=${2:?}; shift 2 ;;
        --image) image=${2:?}; shift 2 ;;
        --date) date_utc=${2:?}; shift 2 ;;
        --existing-tags) existing_file=${2:?}; shift 2 ;;
        *) die "unknown argument: $1" ;;
    esac
done

[[ $channel == testing || $channel == stable ]] || die "--channel must be testing or stable"
[[ -n $date_utc ]] || date_utc=$(date -u +%Y%m%d)
[[ $date_utc =~ ^[0-9]{8}$ ]] || die "--date must be YYYYMMDD"

existing=""
if [[ -n $existing_file ]]; then
    [[ -r $existing_file ]] || die "cannot read $existing_file"
    existing=$(<"$existing_file")
elif [[ -n $image ]]; then
    command -v skopeo >/dev/null || die "skopeo is required to list the existing tags"
    creds=()
    if [[ -n ${REGISTRY_USER:-} && -n ${REGISTRY_TOKEN:-} ]]; then
        creds=(--creds "${REGISTRY_USER}:${REGISTRY_TOKEN}")
    fi
    if ! out=$(skopeo list-tags "${creds[@]}" "docker://${image}" 2>&1); then
        # A package that was never pushed has no tags yet.
        if grep -qiE 'name unknown|not found|404|NAME_UNKNOWN' <<<"$out"; then
            out='{"Tags":[]}'
        else
            echo "$out" >&2
            die "cannot list tags of $image"
        fi
    fi
    existing=$(jq -r '.Tags[]?' <<<"$out")
fi

base="${channel}-${date_utc}"
dated=$base
if grep -qxF -- "$base" <<<"$existing" || grep -qE -- "^${base}\.[0-9]+$" <<<"$existing"; then
    max=$(grep -E -- "^${base}\.[0-9]+$" <<<"$existing" | sed -E 's/.*\.([0-9]+)$/\1/' | sort -n | tail -n 1 || true)
    dated="${base}.$(( ${max:-0} + 1 ))"
fi

echo "default_tag=${channel}"
echo "dated_tag=${dated}"
echo "version=${dated#"${channel}"-}"
echo "tags=${channel} ${dated}"
