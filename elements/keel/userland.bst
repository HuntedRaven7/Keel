# Userland defaults overlay (issue #12): files/userland/ from PR #24.
# Install paths are the "Install paths" table in docs/userland.md (PR #24).
# The profile.d scripts go to /usr/share/factory/etc/ and keel-userland.tmpfiles
# copies them to /etc/profile.d/ (`C` lines) when they are absent.
kind: manual

sources:
  - kind: local
    path: files/userland

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  strip-binaries: ""

config:
  install-commands:
    - install -Dm644 10-keel-prompt.sh "%{install-root}%{datadir}/factory%{sysconfdir}/profile.d/10-keel-prompt.sh"
    - install -Dm644 20-keel-editor.sh "%{install-root}%{datadir}/factory%{sysconfdir}/profile.d/20-keel-editor.sh"
    - install -Dm644 keel-userland.tmpfiles "%{install-root}%{indep-libdir}/tmpfiles.d/keel-userland.conf"
    - install -Dm644 10-keel.motd "%{install-root}%{indep-libdir}/motd.d/10-keel"
    - install -Dm644 10-keel.issue "%{install-root}%{indep-libdir}/issue.d/10-keel.issue"
