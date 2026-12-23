# ethtool 7.2: NIC settings and statistics (issue #38). The netlink
# interface is on by default and uses libmnl. Bash completion installs to the
# default /usr/share/bash-completion/completions when pkg-config cannot locate
# bash-completion, which this element does not depend on.
kind: autotools

sources:
- kind: tar
  url: kernel_pub:software/network/ethtool/ethtool-7.2.tar.xz
  # From https://www.kernel.org/pub/software/network/ethtool/sha256sums.asc
  ref: 44256ddf4631ed08d816b7b8725f4b2e0f05e96b8c7ca64ee5c81449da2b6507

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/libmnl.bst

config:
  install-commands:
    (>):
    - install -Dm644 COPYING "%{install-root}%{datadir}/licenses/keel/ethtool/COPYING"
    - install -Dm644 LICENSE "%{install-root}%{datadir}/licenses/keel/ethtool/LICENSE"
