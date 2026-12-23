# Extension point. Variants and later features add their elements here, so
# elements/keel/deps.bst and the OCI assembly stay unchanged:
#   - the NVIDIA image (#7): driver, open kernel modules, container toolkit
#   - ZFS, if #8 decides to ship it in the image
#   - anything else that must be baked into every Keel image
# Sysexts (#15 to #21) do NOT go here: they ship outside the image.
kind: stack

depends: []
