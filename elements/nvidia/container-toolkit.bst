# NVIDIA Container Toolkit, as built by Dakota (bluefin-nvidia/
# nvidia-container-toolkit.bst, v1.20.3): nvidia-ctk, nvidia-cdi-hook and
# upstream's nvidia-cdi-refresh.service and .path. Keel ships no
# nvidia-container-runtime and no libnvidia-container: Podman and Docker read
# the CDI specification that nvidia-ctk writes to /var/run/cdi/nvidia.yaml.
# A filter keeps the runtime-minimal closure out of the overlay layer (see
# drivers-userspace.bst).
kind: filter

build-depends:
  - dakota.bst:bluefin-nvidia/nvidia-container-toolkit.bst

config:
  exclude:
    - devel
    - debug
  include-orphans: true
