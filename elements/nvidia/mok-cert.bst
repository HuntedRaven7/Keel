# The public certificate of the key that signs the NVIDIA modules, in DER form,
# for `mokutil --import`. The path is part of the interface: ujust nvidia-mok
# (#11) takes it as its default. docs/nvidia.md, "Secure Boot".
#
# files/nvidia/signing/keel-nvidia-signing.crt is public and is committed once
# by a maintainer (docs/nvidia.md, "One-time key setup"). Without it this
# element, and so the image, does not build.
kind: manual

sources:
  - kind: local
    path: files/nvidia/signing
    directory: signing

build-depends:
  - dakota.bst:core/sandbox-tools.bst
  - freedesktop-sdk.bst:components/openssl.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - |
      if [ ! -s signing/keel-nvidia-signing.crt ]; then
        echo "FATAL: files/nvidia/signing/keel-nvidia-signing.crt is missing (docs/nvidia.md, One-time key setup)" >&2
        exit 1
      fi
      install -d "%{install-root}%{datadir}/keel/secure-boot"
      openssl x509 -in signing/keel-nvidia-signing.crt -outform DER \
        -out "%{install-root}%{datadir}/keel/secure-boot/keel-nvidia-signing.der"
      chmod 0644 "%{install-root}%{datadir}/keel/secure-boot/keel-nvidia-signing.der"
