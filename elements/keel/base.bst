# The headless OS foundation: the parts of Dakota's package set that a server
# needs, without GNOME Shell, Mutter, GDM, GTK platform libraries, audio,
# printing, fonts, input methods, Flatpak or gaming pieces.
#
# Dakota's own stack (oci/layers/bluefin-stack.bst -> bluefin/deps.bst ->
# gnome-build-meta's gnomeos-deps/deps.bst) cannot be junctioned and trimmed:
# a stack cannot subtract a dependency. So this stack lists the wanted
# elements one by one, as tuna-os/bst-image-template's explicit-base example
# does. Every element named here keeps its Dakota cache key and downloads from
# cache.projectbluefin.io.
#
# Sources compared at the Dakota pin (elements/dakota.bst):
#   bluefin/deps.bst, oci/layers/bluefin-stack.bst (Dakota)
#   gnomeos-deps/deps.bst, oci/gnomeos/stack.bst (gnome-build-meta)
#   vm/minimal-ostree/deps.bst (freedesktop-sdk)
# Compare them again when you move the pin (docs/base-image.md).
#
# Left out on purpose (desktop or workstation): see docs/base-image.md.
kind: stack

depends:
  # ── Userland foundation (freedesktop-sdk vm/minimal-ostree/deps.bst) ───
  - freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
  - freedesktop-sdk.bst:components/bash-completion.bst
  - freedesktop-sdk.bst:components/bash-config.bst
  - freedesktop-sdk.bst:components/dbus.bst
  - freedesktop-sdk.bst:components/hosts.bst
  - freedesktop-sdk.bst:components/iproute2.bst
  - freedesktop-sdk.bst:components/shadow.bst
  - freedesktop-sdk.bst:components/systemd.bst
  - freedesktop-sdk.bst:components/tzdata.bst
  - freedesktop-sdk.bst:components/usbutils.bst
  - freedesktop-sdk.bst:components/util-linux-full.bst
  - freedesktop-sdk.bst:components/wireless-regdb-bin.bst
  - freedesktop-sdk.bst:components/ca-certificates.bst
  - freedesktop-sdk.bst:components/e2fsprogs.bst
  - freedesktop-sdk.bst:components/xfsprogs.bst
  - freedesktop-sdk.bst:components/btrfs-progs.bst
  - freedesktop-sdk.bst:components/linux-pam.bst
  - freedesktop-sdk.bst:components/openssl.bst
  # Standard text and file tools. Not all of them are reached through other
  # elements' runtime dependencies, and a server needs find, awk and diff.
  - freedesktop-sdk.bst:components/findutils.bst
  - freedesktop-sdk.bst:components/gawk.bst
  - freedesktop-sdk.bst:components/diffutils.bst
  - freedesktop-sdk.bst:components/grep.bst
  - freedesktop-sdk.bst:components/sed.bst
  - freedesktop-sdk.bst:components/bzip2.bst
  - freedesktop-sdk.bst:components/zstd.bst

  # ── From gnome-build-meta's gnomeos-deps/deps.bst and oci/gnomeos/stack.bst
  - gnome-build-meta.bst:gnomeos-deps/preset-all.bst
  - gnome-build-meta.bst:gnomeos-deps/journald-config.bst
  - gnome-build-meta.bst:gnomeos-deps/ld-config.bst
  - gnome-build-meta.bst:gnomeos-deps/modprobe-config.bst
  - gnome-build-meta.bst:gnomeos-deps/sysupdate-config.bst
  - gnome-build-meta.bst:gnomeos-deps/pcrlock-config.bst
  - gnome-build-meta.bst:gnomeos-deps/udev-hide-usr.bst
  - gnome-build-meta.bst:gnomeos-deps/sysext-utils.bst
  - gnome-build-meta.bst:core-deps/systemd-hwdb.bst
  - gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/mokutil.bst
  - freedesktop-sdk.bst:components/linux-firmware.bst

  # ── bootc and the image layout (Dakota's oci/layers/bluefin-stack.bst) ───
  - gnome-build-meta.bst:gnomeos-deps/bootc.bst
  - gnome-build-meta.bst:oci/integration/bootc-config.bst
  - freedesktop-sdk.bst:vm/config/useradd-default.bst
  - freedesktop-sdk.bst:vm/config/sudo.bst
  - dakota.bst:bluefin/bootc-install-config.bst
  - dakota.bst:bluefin/efibootmgr.bst
  - dakota.bst:bluefin/udev-groups.bst
  - dakota.bst:bluefin/kexec-disable.bst
  - dakota.bst:bluefin/bindmounts.bst

  # ── Dakota's userland choices, kept as Dakota ships them ────────────────
  - dakota.bst:bluefin/uutils-coreutils.bst
  - dakota.bst:bluefin/sudo-rs.bst
  - dakota.bst:bluefin/password-auth.bst

  # Kernel, modules and initramfs are NOT here: they ship in Dakota's boot
  # layer (oci/layers/boot.bst), which oci/keel.bst appends on top.

(?):
- arch == "x86_64":
    depends:
      (>):
      # CPU microcode for the initramfs, and Intel's thermal daemon.
      - gnome-build-meta.bst:gnomeos-deps/microcode.bst
      - gnome-build-meta.bst:gnomeos-deps/thermald.bst
