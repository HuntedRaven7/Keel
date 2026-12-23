# Hardware enablement overlay (issue #8): files/hardware/ from PR #24.
# Install paths are the "Install paths" table in docs/hardware.md (PR #24).
# Edit the file list here when files/hardware/ gains a file; do not edit
# files/hardware/ from this element's PR.
# The preset enables systemd-timesyncd, which freedesktop-sdk's systemd element
# ships (units, sysusers entry); irqbalance, tuned and chrony are not enabled
# because no element exists for them (issue #38).
kind: manual

sources:
  - kind: local
    path: files/hardware

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - install -Dm644 10-keel-hardware.preset "%{install-root}%{indep-libdir}/systemd/system-preset/10-keel-hardware.preset"
    - install -Dm644 10-keel-lid.conf "%{install-root}%{indep-libdir}/systemd/logind.conf.d/10-keel-lid.conf"
    - install -Dm644 90-keel-sysctl.conf "%{install-root}%{indep-libdir}/sysctl.d/90-keel.conf"
    - install -Dm755 keel-fwupd-notify "%{install-root}%{libexecdir}/keel-fwupd-notify"
    - install -Dm644 keel-fwupd-notify.service "%{install-root}%{indep-libdir}/systemd/system/keel-fwupd-notify.service"
    - install -Dm644 keel-fwupd-notify.timer "%{install-root}%{indep-libdir}/systemd/system/keel-fwupd-notify.timer"
    - install -Dm644 keel-modules.conf "%{install-root}%{indep-libdir}/modules-load.d/keel.conf"
    - install -Dm644 keel-tuned.tmpfiles "%{install-root}%{indep-libdir}/tmpfiles.d/keel-tuned.conf"
    # Empty zram-generator config: no zram device (inert until a zram-generator is added).
    - install -Dm644 zram-generator.conf "%{install-root}%{indep-libdir}/systemd/zram-generator.conf"
    # Mask the sleep targets with vendor-directory symlinks to /dev/null, as
    # files/hardware/masks/README describes. Created here instead of copied so
    # the result does not depend on how the local source treats symlinks.
    - |
      install -d "%{install-root}%{indep-libdir}/systemd/system"
      for t in sleep suspend hibernate hybrid-sleep; do
        ln -sf /dev/null "%{install-root}%{indep-libdir}/systemd/system/${t}.target"
      done
