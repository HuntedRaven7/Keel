# projectbluefin/dakota, the base of the Keel image. Everything that is not
# under elements/keel/ or elements/oci/ comes from here through this junction.
#
# Pin: the newest commit of Dakota's `testing` branch whose build.yml push run
# succeeded (so Dakota's CI filled cache.projectbluefin.io for it and its
# elements download instead of compiling). Picked 2026-12-22.
#
# HOW TO BUMP (Renovate-friendly, only `url` and `ref` change):
#   just update-dakota          # finds the newest green commit, rewrites both
# or by hand:
#   1. sha=$(gh api 'repos/projectbluefin/dakota/actions/workflows/build.yml/runs?branch=testing&event=push&status=success&per_page=1' --jq '.workflow_runs[0].head_sha')
#   2. put it in the url below
#   3. ref = sha256 of that tarball: curl -fsSL <url> | sha256sum
# Then compare include/ and elements/oci/ with Dakota's copies (docs/base-image.md).
#
# Keep config: as it is. Another option value or override gives Dakota's
# elements other cache keys and you build them yourself.
kind: junction

sources:
- kind: tar
  url: https://github.com/projectbluefin/dakota/archive/c3ddfd04381a0194fdae1e644a2bc9a69f0ddf43.tar.gz
  ref: c779ccd83a95fff855619d9d604dcb5d1600cf223f68b2ffa938c9fc8b68a4d4

config:
  options:
    arch: '%{arch}'
  overrides:
    # Keel's os-release and image-info.json in place of Bluefin's. Only the
    # elements that stage it rebuild: the stacks and the image assembly.
    oci/os-release.bst: keel/os-release.bst
