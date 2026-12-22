# NVIDIA system configuration (files/nvidia/config): kernel arguments, module
# loading, the nouveau blacklist, nvidia-persistenced, device nodes, the CDI
# ordering drop-in and the unit enablement. Install paths are the `# Install:`
# header of each file.
#
# No runtime dependencies on purpose: the overlay layer may hold only NVIDIA
# files, and runtime-minimal is already in the base.
kind: manual

sources:
  - kind: local
    path: files/nvidia/config

build-depends:
  - dakota.bst:core/sandbox-tools.bst

variables:
  strip-binaries: ""
  units: "%{indep-libdir}/systemd/system"

config:
  install-commands:
    - install -Dm644 10-nvidia.toml "%{install-root}%{indep-libdir}/bootc/kargs.d/10-nvidia.toml"
    - install -Dm644 nvidia-modprobe.conf "%{install-root}%{indep-libdir}/modprobe.d/nvidia.conf"
    - install -Dm644 blacklist-nouveau.conf "%{install-root}%{indep-libdir}/modprobe.d/blacklist-nouveau.conf"
    - install -Dm644 nvidia-modules-load.conf "%{install-root}%{indep-libdir}/modules-load.d/nvidia.conf"
    - install -Dm644 nvidia-persistenced.conf "%{install-root}%{indep-libdir}/sysusers.d/nvidia-persistenced.conf"
    - install -Dm644 nvidia-persistenced.service "%{install-root}%{units}/nvidia-persistenced.service"
    - install -Dm644 keel-nvidia-device-nodes.service "%{install-root}%{units}/keel-nvidia-device-nodes.service"
    - install -Dm644 nvidia-cdi-refresh-keel.conf "%{install-root}%{units}/nvidia-cdi-refresh.service.d/10-keel.conf"
    - install -Dm644 80-keel-nvidia.preset "%{install-root}%{indep-libdir}/systemd/system-preset/80-keel-nvidia.preset"
    # Enable the units in the image itself. A preset applies on first boot
    # only, so a system that upgrades into this image would never get them.
    # nvidia-cdi-refresh.{path,service} come from container-toolkit.bst.
    - |
      install -d "%{install-root}%{units}/multi-user.target.wants"
      for unit in keel-nvidia-device-nodes.service nvidia-persistenced.service \
                  nvidia-cdi-refresh.path nvidia-cdi-refresh.service; do
        ln -s "../${unit}" "%{install-root}%{units}/multi-user.target.wants/${unit}"
      done
