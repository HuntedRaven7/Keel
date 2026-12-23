# The image's root file system, as Dakota's oci/layers/bluefin.bst builds it,
# minus the Homebrew toolchain (Homebrew is installed on demand by
# `ujust brew`, issue #12).
kind: compose

build-depends:
  - oci/layers/keel-stack.bst

config:
  exclude:
    - devel
    - debug
    - static-blocklist
