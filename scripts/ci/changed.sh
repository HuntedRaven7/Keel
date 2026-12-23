#!/usr/bin/env bash
# Decide what build.yml does for this event.
# Licensed under Apache-2.0 (see repository LICENSE).
#
# Environment: EVENT_NAME, REF_NAME (branch; head branch for pull requests),
#   BASE_SHA, HEAD_SHA, PUSH_IMAGE (workflow_dispatch input, default true).
# Needs a checkout with enough history to diff BASE_SHA..HEAD_SHA.
#
# Output (KEY=VALUE, fit for $GITHUB_OUTPUT):
#   build=true|false    run the BuildStream build and the image jobs
#   push=true|false     push the image to GHCR and sign it (testing only)
#   promote=true|false  copy the tested :testing digest to :stable (no build)
#   channel=testing|stable|   the tag channel; empty when nothing is pushed or promoted
#
# Rules:
#   pull_request                      build when a build input changed, never push
#   push to testing                   build when a build input changed, push
#   push to stable                    never build: :stable is a copy of the tested
#                                     :testing digest (docs/ci-pipeline.md), promote
#   workflow_dispatch on testing      always build, push unless PUSH_IMAGE=false
#   workflow_dispatch on stable       no build, promote unless PUSH_IMAGE=false
#   workflow_dispatch elsewhere       always build, never push
set -euo pipefail

event=${EVENT_NAME:?}
ref=${REF_NAME:?}
base=${BASE_SHA:-}
head=${HEAD_SHA:-HEAD}

# Paths that change the image or how CI builds and VM-tests it. Documentation does not.
inputs_re='^(elements/|files/|include/|project\.conf$|Justfile$|Containerfile$|buildstream-ci\.conf$|scripts/ci/(tags|debknife|smoke-vm|sysext-vm-test)\.sh$|\.github/workflows/build\.yml$)'

channel=""
case $ref in testing | stable) channel=$ref ;; esac

build=true
case $event in
    pull_request | push)
        if [[ $event == push && $ref == stable ]]; then
            build=false
        elif [[ -z $base || $base =~ ^0+$ ]] || ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
            echo "changed.sh: no usable base commit; building" >&2
        elif names=$(git diff --name-only "$base" "$head") && grep -Eq "$inputs_re" <<<"$names"; then
            build=true
        else
            build=false
        fi
        ;;
    workflow_dispatch) [[ $ref == stable ]] && build=false || build=true ;;
    *) echo "changed.sh: unexpected event $event" >&2; exit 2 ;;
esac

push=false promote=false
case $event in
    push) [[ -n $channel ]] && push=true ;;
    workflow_dispatch) [[ -n $channel && ${PUSH_IMAGE:-true} != false ]] && push=true ;;
esac
# A push to stable copies an image; only testing builds and pushes one.
if [[ $push == true && $channel == stable ]]; then push=false promote=true; fi
[[ $push == true || $promote == true ]] || channel=""

echo "build=$build"
echo "push=$push"
echo "promote=$promote"
echo "channel=$channel"
