# The NVIDIA overlay layer: Dakota's boot layer (kernel, modules, initramfs),
# the Keel-signed NVIDIA open kernel modules next to the kernel modules,
# depmod over both, the userspace driver, the container toolkit and the Keel
# NVIDIA configuration. oci/keel-nvidia.bst appends it to oci/keel-base.bst as
# one layer, in place of the boot layer that oci/keel.bst appends.
#
# What this replaces, as in Dakota's bluefin-nvidia-boot.bst: the plain boot
# layer's modules.dep must know the NVIDIA modules, so there is exactly one
# boot layer and it is this one.
#
# The userspace files are not in the base image, so the base's own setup steps
# (oci/keel-base.bst) never saw them. The ones that matter here are done below:
# the SONAME links and the linker cache. Users and presets are not needed:
# systemd-sysusers creates nvidia-persistenced at boot and the units are enabled
# with .wants symlinks (elements/nvidia/config.bst).
#
# Every dependency must stage only its own files. ownership_metadata.py
# finalize-overlay rejects a layer that touches anything the base owns.
kind: script

build-depends:
  # Shell and coreutils; runtime-minimal carries none since freedesktop-sdk 26.08.
  - dakota.bst:core/sandbox-tools.bst
  # ldconfig and python3 (oci-builder pulls the runtime-gnu stack).
  - freedesktop-sdk.bst:components/oci-builder.bst
  - freedesktop-sdk.bst:components/sed.bst
  - freedesktop-sdk.bst:components/grep.bst
  - freedesktop-sdk.bst:components/kmod.bst
  - freedesktop-sdk.bst:components/findutils.bst
  # Dakota's boot layer, as oci/keel.bst appends it.
  - filename: dakota.bst:oci/layers/boot.bst
    config:
      location: /boot-set
  # NVIDIA userspace, configuration and the signed kernel modules.
  - filename: nvidia/stack.bst
    config:
      location: /boot-set
  - filename: nvidia/signed-modules.bst
    config:
      location: /boot-set
  # The base root file system, only to rebuild the linker cache over it.
  - filename: oci/layers/keel.bst
    config:
      location: /base-layer

config:
  commands:
    # A headless server has no use for these parts of Dakota's driver
    # element: the 32-bit libraries (Steam and Wine), the Wine DLLs for DLSS
    # and nvidia-settings (GTK).
    - |
      set -eu
      rm -rf /boot-set/usr/lib/i386-linux-gnu "/boot-set%{libdir}/nvidia/wine"
      rm -f "/boot-set%{bindir}/nvidia-settings" \
            /boot-set/usr/share/applications/nvidia-settings.desktop \
            /boot-set/usr/share/pixmaps/nvidia-settings.png
      for dir in "/boot-set%{libdir}/nvidia" /boot-set/usr/share/applications /boot-set/usr/share/pixmaps; do
        rmdir --ignore-fail-on-non-empty "$dir" 2>/dev/null || true
      done

    # Exactly one kernel: the NVIDIA modules were built against the kernel in
    # Dakota's boot layer or this fails. Both come from the same Dakota pin.
    - |
      set -eu
      versions="$(ls -1 /boot-set/usr/lib/modules)"
      if [ -z "$versions" ] || [ "$(printf '%s\n' "$versions" | wc -l)" -ne 1 ]; then
        echo "FATAL: expected exactly one kernel under /usr/lib/modules, found:" >&2
        echo "$versions" >&2
        echo "The NVIDIA modules were built against a different kernel than the boot layer's." >&2
        exit 1
      fi
      test -f "/boot-set/usr/lib/modules/$versions/vmlinuz"
      test -f "/boot-set/usr/lib/modules/$versions/initramfs.img"
      if [ -z "$(find "/boot-set/usr/lib/modules/$versions" -name 'nvidia*.ko*' -print -quit)" ]; then
        echo "FATAL: no NVIDIA kernel module under /usr/lib/modules/$versions" >&2
        exit 1
      fi

    # SONAME links that the driver's .manifest does not declare. ldconfig -n
    # touches only the directory it is given and writes no cache.
    - |
      set -eu
      ldconfig -n -r /boot-set "%{libdir}"

    # The linker cache of the whole image. The base's /etc/ld.so.cache does not
    # list the NVIDIA libraries, so libnvidia-ml.so.1 (nvidia-smi) and
    # libcuda.so.1 would not resolve, and nvidia-ctk could not find the libraries
    # to put in the CDI specification. Copy the new libraries next to the base's,
    # run ldconfig as oci/keel-base.bst does and keep the cache. Run from the
    # base and /boot-set copies only: nothing is changed in the layer except the
    # cache.
    - |
      set -eu
      mkdir -p "/base-layer%{libdir}"
      cp -a "/boot-set%{libdir}/." "/base-layer%{libdir}/"
      if [ -d /boot-set/etc/ld.so.conf.d ]; then
        mkdir -p /base-layer/etc/ld.so.conf.d
        cp -a /boot-set/etc/ld.so.conf.d/. /base-layer/etc/ld.so.conf.d/
      fi
      ldconfig -r /base-layer -f /base-layer/etc/ld.so.conf
      install -Dm644 /base-layer/etc/ld.so.cache /boot-set/etc/ld.so.cache

    # depmod over the kernel's modules and the NVIDIA modules together.
    # depmod resolves its module directory under -b as /lib/modules or
    # /usr/lib/modules depending on how kmod was built; the temporary link makes
    # both spellings reach the staged tree.
    - |
      set -eu
      version="$(ls -1 /boot-set/usr/lib/modules)"
      ln -s usr/lib /boot-set/lib
      depmod -b /boot-set -a "$version"
      rm /boot-set/lib
      dep="/boot-set/usr/lib/modules/$version/modules.dep"
      test -f "$dep"
      # What upstream's nvidia-cdi-refresh.service checks (ExecCondition) before it
      # generates the CDI specification.
      if ! grep -qE '/(nvidia|nvidia-current)[.]ko' "$dep"; then
        echo "FATAL: modules.dep does not list the nvidia module; nvidia-cdi-refresh.service would skip" >&2
        exit 1
      fi
      for debug_file in vmlinux System.map; do
        if [ -e "/boot-set/usr/lib/modules/$version/$debug_file" ]; then
          echo "FATAL: the layer carries $debug_file" >&2
          exit 1
        fi
      done

    # The files that the units and ujust need.
    - |
      set -eu
      for path in "%{bindir}/nvidia-smi" "%{bindir}/nvidia-persistenced" "%{bindir}/nvidia-modprobe" \
                  "%{bindir}/nvidia-ctk" "%{bindir}/nvidia-cdi-hook" \
                  "%{indep-libdir}/systemd/system/nvidia-cdi-refresh.service" \
                  "%{indep-libdir}/systemd/system/nvidia-cdi-refresh.path" \
                  "%{indep-libdir}/bootc/kargs.d/10-nvidia.toml" \
                  "%{datadir}/keel/secure-boot/keel-nvidia-signing.der"; do
        if [ ! -e "/boot-set$path" ]; then
          echo "FATAL: $path is missing from the NVIDIA layer" >&2
          exit 1
        fi
      done
      if [ -z "$(find /boot-set/usr/lib/firmware/nvidia -name '*.bin' -print -quit 2>/dev/null)" ]; then
        echo "FATAL: no NVIDIA GSP firmware under /usr/lib/firmware/nvidia" >&2
        exit 1
      fi

    - cp -a /boot-set/. "%{install-root}/"
