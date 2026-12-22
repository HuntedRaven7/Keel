# Network, firewall and SSH defaults overlay (issue #9): files/network/ from PR #24.
# Install paths are the "Install paths" table in docs/network.md (PR #24).
# The sshd drop-in goes to /usr/share/factory/etc/ and keel-network.tmpfiles
# copies it to /etc/ssh/sshd_config.d/ (a `C` line) when it is absent.
kind: manual

sources:
  - kind: local
    path: files/network

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - install -Dm644 10-keel-network.preset "%{install-root}%{indep-libdir}/systemd/system-preset/10-keel-network.preset"
    - install -Dm644 10-keel-nm.conf "%{install-root}%{indep-libdir}/NetworkManager/conf.d/10-keel.conf"
    - install -Dm644 10-keel-resolved.conf "%{install-root}%{indep-libdir}/systemd/resolved.conf.d/10-keel.conf"
    - install -Dm644 keel-network.tmpfiles "%{install-root}%{indep-libdir}/tmpfiles.d/keel-network.conf"
    - install -Dm644 keel-nftables.service "%{install-root}%{indep-libdir}/systemd/system/keel-nftables.service"
    - install -Dm644 keel.nft "%{install-root}%{indep-libdir}/keel/nftables.nft"
    - install -Dm644 10-keel-sshd.conf "%{install-root}%{datadir}/factory%{sysconfdir}/ssh/sshd_config.d/10-keel.conf"
