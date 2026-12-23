# Provenance of the overlay layer for chunkah (oci/chunkah/keel-nvidia.bst):
# the NVIDIA files and the kernel modules, plus the elements that Dakota's boot
# layer is made of, so that the kernel and the initramfs keep the same owners
# as in oci/keel.bst.
kind: stack

depends:
  - dakota.bst:oci/layers/boot-stack.bst
  - nvidia/stack.bst
  - nvidia/signed-modules.bst
