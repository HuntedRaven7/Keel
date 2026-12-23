# Chunkah ownership for oci/layers/keel.bst: which element owns each file.
# `just chunkify` uses it to split the image into one layer per component, so
# an update downloads only the components that changed (OTA deltas, #3).
kind: chunkah-ownership

build-depends:
  - oci/layers/keel.bst
  - oci/layers/keel-stack.bst

config:
  layer-dependency: oci/layers/keel.bst
  provenance-dependencies:
    - oci/layers/keel-stack.bst
