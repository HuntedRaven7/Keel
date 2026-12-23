# File capabilities that Keel sets on top of freedesktop-sdk's.
#
# newuidmap and newgidmap need both cap_setuid and cap_setgid: rootless
# Docker and Podman use them to write uid_map and gid_map for a user
# namespace. components/shadow.bst grants only one capability to each
# (cap_setuid to newuidmap, cap_setgid to newgidmap), and never the setuid
# bit. This element replaces both sets with `cap_setuid,cap_setgid=ep`.
#
# How it reaches the image: BuildStream artifacts keep neither xattrs nor
# modes, so integration happens in an "initial script". oci/keel-base.bst runs
# prepare-image.sh with LD_PRELOAD=fakecap.so and FAKECAP_DB=/fakecap, and
# prepare-image.sh runs every dependency's `initial-script` in dependency
# order. `setcap` then writes into fakecap's database, and build-oci puts
# security.capability on the file in the OCI layer. This is the mechanism
# of shadow.bst and Dakota's bluefin/nethogs.bst. Because the scripts run in
# dependency order, this element depends on shadow.bst so that its setcap runs
# after shadow's and wins.
#
# `just check-caps` reads the capabilities back from the exported image.
kind: stack

depends:
  - freedesktop-sdk.bst:components/shadow.bst

public:
  initial-script:
    script: |
      #!/bin/bash
      set -eu
      sysroot="${1}"
      for f in newuidmap newgidmap; do
        setcap cap_setuid,cap_setgid=ep "${sysroot}%{bindir}/${f}"
      done
