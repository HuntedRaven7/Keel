# Network, firewall and SSH defaults overlay (issue #9): files/network/ from PR #24.
# Install paths are the `# Install:` header of each file.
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
    # Deviation from files/network/10-keel-sshd.conf's `# Install:` line.
    # freedesktop-sdk's openssh appends `Include /etc/ssh/sshd_config.d/*.conf`
    # to sshd_config and nothing reads /usr/lib/ssh/sshd_config.d, so the
    # drop-in goes under /etc (the image's /etc is the default for new
    # deployments). Re-check when the openssh element changes.
    - install -Dm644 10-keel-sshd.conf "%{install-root}%{sysconfdir}/ssh/sshd_config.d/10-keel.conf"
