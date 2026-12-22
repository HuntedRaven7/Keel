# First-user service from the installer (issue #10): installer/firstboot/ from
# PR #26. The installer writes a hand-off directory (/var/lib/keel/first-user)
# and this service creates the account on first boot. installer/firstboot/Containerfile
# layers the same two files for the qcow2 test build; baking them in here is
# what its comment asks for ("until the main image build ships these files").
kind: manual

sources:
  - kind: local
    path: installer/firstboot

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - install -Dm755 keel-first-user "%{install-root}%{libexecdir}/keel-first-user"
    - install -Dm644 keel-first-user.service "%{install-root}%{indep-libdir}/systemd/system/keel-first-user.service"
    - |
      install -d "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants"
      ln -sf ../keel-first-user.service "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants/keel-first-user.service"
