#!/usr/bin/env bash
# JSON summary of the tree difference between two refs, in the shape that the
# render-pr-body action takes as diff_json. Usage: tree-diff.sh FROM TO
# {"files_changed":N,"insertions":N,"deletions":N,"files":[{"path":..,"insertions":N,"deletions":N},..]}
# The file list is capped at 50 entries.
set -euo pipefail
git diff --numstat --no-renames "${1:?usage: tree-diff.sh FROM TO}" "${2:?}" | jq -R -s -c '
  [split("\n")[] | select(length > 0) | split("\t") | {
    path: .[2],
    insertions: (if .[0] == "-" then null else (.[0] | tonumber) end),
    deletions:  (if .[1] == "-" then null else (.[1] | tonumber) end)
  }] | {
    files_changed: length,
    insertions: (map(.insertions // 0) | add // 0),
    deletions:  (map(.deletions // 0) | add // 0),
    files: .[0:50]
  }'
