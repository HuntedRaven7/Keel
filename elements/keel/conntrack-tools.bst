# conntrack-tools 1.4.9: the `conntrack` CLI, plus conntrackd and nfct.
# kubeadm preflight checks for `conntrack`, and kube-proxy uses it to flush
# stale UDP entries (issue #38). sbindir is /usr/bin in freedesktop-sdk.
#
# Options: the cthelper and cttimeout helpers are off. Together they would
# pull in libnetfilter_cthelper, libnetfilter_cttimeout and libnetfilter_queue,
# none of which `conntrack` needs. Systemd notify support is off by default
# (no libsystemd in the build dependencies). Neither conntrackd's units nor
# its config are installed or enabled.
kind: autotools

sources:
- kind: tar
  url: netfilter_pub:conntrack-tools/conntrack-tools-1.4.9.tar.xz
  # Published at https://www.netfilter.org/pub/conntrack-tools/conntrack-tools-1.4.9.tar.xz.sha256sum
  ref: c15afe488a8d408c9d6d61e97dbd19f3c591942f62c13df6453a961ca4231cae

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- keel/libnfnetlink.bst
- keel/libnetfilter-conntrack.bst
- freedesktop-sdk.bst:components/libmnl.bst
# glibc has no <rpc/rpc_msg.h>; configure falls back to libtirpc.
- freedesktop-sdk.bst:components/libtirpc.bst

variables:
  conf-local: >-
    --disable-cthelper
    --disable-cttimeout

config:
  install-commands:
    (>):
    - install -Dm644 COPYING "%{install-root}%{datadir}/licenses/keel/conntrack-tools/COPYING"
