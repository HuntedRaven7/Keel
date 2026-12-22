# libnetfilter_conntrack: conntrack netlink library, required by
# conntrack-tools (issue #38). No cached element exists at the Dakota pin.
kind: autotools

sources:
- kind: tar
  url: netfilter_pub:libnetfilter_conntrack/libnetfilter_conntrack-1.1.1.tar.xz
  # Published at https://www.netfilter.org/pub/libnetfilter_conntrack/libnetfilter_conntrack-1.1.1.tar.xz.sha256sum
  ref: 769d3eaf57fa4fbdb05dd12873b6cb9a5be7844d8937e222b647381d44284820

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
# configure requires libnfnetlink >= 1.0.0 and libmnl >= 1.0.3.
- keel/libnfnetlink.bst
- freedesktop-sdk.bst:components/libmnl.bst

config:
  install-commands:
    (>):
    - install -Dm644 COPYING "%{install-root}%{datadir}/licenses/keel/libnetfilter-conntrack/COPYING"
