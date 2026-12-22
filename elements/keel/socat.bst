# socat 1.8.1.3 (latest stable; 2.0.0 is still beta): relay between two
# byte streams. kubeadm preflight checks for `socat`, and the kubelet uses it
# for `kubectl port-forward` with some runtimes (issue #38).
#
# readline and libwrap are off (interactive history and tcpd are not needed
# on a server). OpenSSL stays on for the OPENSSL address type. FIPS support
# is off.
kind: autotools

sources:
- kind: tar
  url: dest_unreach:socat-1.8.1.3.tar.gz
  # Upstream publishes no checksum file. This value is the sha256 of the
  # tarball from dest-unreach.org and matches the checksum Homebrew
  # pins for the same release.
  ref: 06602ffd591e98c75b3dc1d66f0f19136cc666b0b2d95caad987d6ab2cb28097

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/openssl.bst

variables:
  # Build in the source tree: socat's Makefile does not target a separate
  # build directory. An empty value is the autotools element's in-tree mode.
  build-dir: ''
  conf-local: >-
    --disable-readline
    --disable-libwrap
    --disable-fips

config:
  install-commands:
    (>):
    - install -Dm644 COPYING "%{install-root}%{datadir}/licenses/keel/socat/COPYING"
    - install -Dm644 COPYING.OpenSSL "%{install-root}%{datadir}/licenses/keel/socat/COPYING.OpenSSL"
