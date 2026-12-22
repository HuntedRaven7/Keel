# First-user service from the installer (issue #10): installer/firstboot/ from
# PR #26. The installer writes a hand-off directory (/var/lib/keel/first-user)
# and keel-first-user.service creates the account on first boot. The service
# exits 0 and is skipped (ConditionPathExists) when
# /var/lib/keel/first-user/name is absent, so an image without a hand-off
# directory boots as before.
#
# installer/firstboot/Containerfile layers the same two files for the qcow2
# test build (`installer/build.sh --with-firstboot`). With this element in the
# image, that flag is no longer needed: installer/build.sh should stop using it
# once this PR merges (docs/base-image.md).
#
# The unit is enabled by a preset (10-keel-firstboot.preset), like the other
# Keel units, not by a wants symlink.
#
# Tools that keel-first-user runs, and the element that provides each:
#   useradd, chpasswd  components/shadow.bst
#   sshd               components/openssh-systemd.bst (unit ordering only)
#   getent             bootstrap/glibc.bst
#   id, cut, install, rm   dakota.bst:bluefin/uutils-coreutils.bst
#   bash               bootstrap/bash.bst (the script uses #!/usr/bin/bash)
kind: manual

sources:
  - kind: local
    path: installer/firstboot

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
  - freedesktop-sdk.bst:components/shadow.bst
  - freedesktop-sdk.bst:components/openssh-systemd.bst
  - freedesktop-sdk.bst:bootstrap/glibc.bst
  - freedesktop-sdk.bst:bootstrap/bash.bst
  - dakota.bst:bluefin/uutils-coreutils.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - install -Dm755 keel-first-user "%{install-root}%{libexecdir}/keel-first-user"
    - install -Dm644 keel-first-user.service "%{install-root}%{indep-libdir}/systemd/system/keel-first-user.service"
    - |
      install -d "%{install-root}%{indep-libdir}/systemd/system-preset"
      cat >"%{install-root}%{indep-libdir}/systemd/system-preset/10-keel-firstboot.preset" <<EOF
      enable keel-first-user.service
      EOF
