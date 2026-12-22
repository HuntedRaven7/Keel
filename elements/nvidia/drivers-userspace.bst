# The NVIDIA driver without its kernel modules: userspace libraries (CUDA,
# NVML, OpenGL, Vulkan, EGL, NVENC), nvidia-smi, nvidia-persistenced,
# nvidia-modprobe, the GSP firmware and the .run installer's licence.
#
# This is Dakota's bluefin-nvidia/nvidia-drivers.bst, taken from the Dakota
# cache. Its version is Dakota's choice (620.85.02 at the current pin), so the
# kernel modules and the userspace libraries always come from one .run file.
# A filter stages only the one build dependency's own files: Dakota's element
# depends on runtime-minimal, and that closure is already in the base image.
# The overlay layer must hold the NVIDIA files and nothing else.
kind: filter

build-depends:
  - dakota.bst:bluefin-nvidia/nvidia-drivers.bst

config:
  exclude:
    - kernel-modules
    - devel
    - debug
  include-orphans: true
