# 0006. ZFS kernel strategy

- Status: Proposed (needs research)
- Issue: #8, #3

## Context

OpenZFS supports only certain kernels.

## Options (from #8)

- Pin an older LTS kernel in the BuildStream build.
- Vendor an Ubuntu kernel.

Also open: ship ZFS as a sysext or as part of the image. The NVIDIA image ([ADR 0003](0003-nvidia-is-a-separate-image.md)) shares the kernel choice.

## Decision

None yet.
