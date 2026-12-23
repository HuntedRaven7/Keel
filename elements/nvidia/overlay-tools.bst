# Build-time helper for oci/keel-nvidia.bst: lists the paths the overlay layer
# may add and checks that it replaces nothing in the base. Staged only into
# that element, never into the image.
kind: import

sources:
  - kind: local
    path: files/nvidia/overlay

config:
  target: /overlay-tools
