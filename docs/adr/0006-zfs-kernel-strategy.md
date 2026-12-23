# 0006. ZFS kernel strategy

- Status: Proposed (needs research)
- Issue: #8, #3

## Context

OpenZFS supports only certain kernels.

## Options (from #8)

- Pin an older LTS kernel in the BuildStream build.
- Vendor an Ubuntu kernel.

Also open: ship ZFS as a sysext or as part of the image. The NVIDIA image ([ADR 0003](0003-nvidia-is-a-separate-image.md)) shares the kernel choice.

## Direction

The kernel stays at Dakota's. ZFS is not coupled to #3, because changing the kernel affects the initramfs, the NVIDIA modules and caches (blast radius). The status stays Proposed until ZFS packaging is settled.
