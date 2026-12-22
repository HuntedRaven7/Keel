# ujust recipes overlay (issue #11): files/just/ from PR #25, installed into
# /usr/share/ublue-os/just/ (including lib/), where projectbluefin/common's
# 00-entry.just imports 60-custom.just. bluefin/common.bst (a dependency of
# uupd, see keel/packages.bst) provides `ujust` and 00-entry.just.
kind: manual

sources:
  - kind: local
    path: files/just

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - dakota.bst:bluefin/common.bst
  - gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/just.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - |
      dest="%{install-root}%{datadir}/ublue-os/just"
      install -d "${dest}/lib"
      for f in *.just; do
        install -Dm644 "${f}" "${dest}/${f}"
      done
      # The recipes `exec` these scripts.
      for f in lib/*.sh; do
        install -Dm755 "${f}" "${dest}/${f}"
      done
