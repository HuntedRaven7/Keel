# Everything in the Keel image. oci/layers/keel-stack.bst depends on this.
kind: stack

depends:
  - keel/base.bst
  - keel/packages.bst
  - keel/capabilities.bst
  - keel/hardware.bst
  - keel/network.bst
  - keel/userland.bst
  - keel/just.bst
  - keel/firstboot.bst
  - keel/extra.bst
