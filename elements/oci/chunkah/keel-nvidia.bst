# Chunkah ownership for the NVIDIA overlay layer, as oci/chunkah/keel.bst does
# for the root file system. oci/keel-nvidia.bst merges it with the base's
# sidecar (ownership_metadata.py finalize-overlay); the rewritten linker
# cache and the depmod output have no component and fall back to the
# integration owner.
kind: chunkah-ownership

build-depends:
  - nvidia/overlay.bst
  - nvidia/overlay-stack.bst

config:
  layer-dependency: nvidia/overlay.bst
  provenance-dependencies:
    - nvidia/overlay-stack.bst
