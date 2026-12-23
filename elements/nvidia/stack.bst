# Everything the NVIDIA image adds to the Keel root file system, except the
# kernel modules (signed-modules.bst). Every dependency stages only its own
# files; see overlay.bst.
kind: stack

depends:
  - nvidia/drivers-userspace.bst
  - nvidia/container-toolkit.bst
  - nvidia/config.bst
  - nvidia/mok-cert.bst
