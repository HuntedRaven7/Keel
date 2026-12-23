# Dakota's NVIDIA open kernel modules (bluefin-nvidia/nvidia-kernel-modules.bst,
# built against Dakota's kernel in the same junction), signed with the Keel
# NVIDIA module signing key. The signed copies replace the unsigned ones
# through the overlap whitelist, as in Dakota's bluefin-nvidia/
# nvidia-signed-modules.bst. The key is a local source, so the driver build
# stays the cached Dakota artifact.
#
# SAME ISOLATION RULE AS DAKOTA'S SIGNING ELEMENTS: build this only with no
# push remotes and no remote execution. A pushed source, a failed build's cached
# buildtree or a remote execution input would upload the private key to a CAS.
# docs/nvidia.md, "How CI builds the image".
kind: manual

sources:
  - kind: local
    path: files/nvidia/signing

build-depends:
  - dakota.bst:core/sandbox-tools.bst
  - freedesktop-sdk.bst:components/findutils.bst
  - freedesktop-sdk.bst:components/kmod.bst
  - freedesktop-sdk.bst:components/openssl.bst
  - freedesktop-sdk.bst:components/sed.bst
  - freedesktop-sdk.bst:components/sign-file.bst
  - freedesktop-sdk.bst:components/zstd.bst

depends:
  - dakota.bst:bluefin-nvidia/nvidia-kernel-modules.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - |
      mkdir -p "%{install-root}/usr/lib"
      cp -rT /usr/lib/modules "%{install-root}/usr/lib/modules"
    - bash sign-modules.sh "%{install-root}/usr/lib/modules"

public:
  bst:
    overlap-whitelist:
      - /usr/lib/modules/**
