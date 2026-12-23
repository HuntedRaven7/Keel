# libnfnetlink: low-level netfilter netlink library, required by
# libnetfilter_conntrack and conntrack-tools (issue #38). No cached element
# exists in freedesktop-sdk, gnome-build-meta, freedesktop-sdk-extra or Dakota.
# Upstream is in maintenance mode; 1.0.2 is the last release.
kind: autotools

sources:
- kind: tar
  url: netfilter_pub:libnfnetlink/libnfnetlink-1.0.2.tar.bz2
  # Published at https://www.netfilter.org/pub/libnfnetlink/libnfnetlink-1.0.2.tar.bz2.sha256sum
  ref: b064c7c3d426efb4786e60a8e6859b82ee2f2c5e49ffeea640cfe4fe33cbc376

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

# strip-binaries keeps freedesktop-sdk's default (debug symbols go to the
# debug split); this element installs compiled code.
config:
  install-commands:
    (>):
    - install -Dm644 COPYING "%{install-root}%{datadir}/licenses/keel/libnfnetlink/COPYING"
