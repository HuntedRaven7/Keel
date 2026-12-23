# The integration commands of every element in the image; oci/keel-base.bst
# runs them once on the composed root.
kind: collect_initial_scripts

build-depends:
  - oci/layers/keel-stack.bst

config:
  path: /initial_scripts
