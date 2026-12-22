# Userland defaults overlay (issue #12): files/userland/ from PR #24.
# Install paths are the `# Install:` header of each file.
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
    - install -Dm644 10-keel-prompt.sh "%{install-root}%{sysconfdir}/profile.d/10-keel-prompt.sh"
    - install -Dm644 20-keel-editor.sh "%{install-root}%{sysconfdir}/profile.d/20-keel-editor.sh"
    - install -Dm644 10-keel.motd "%{install-root}%{indep-libdir}/motd.d/10-keel"
    - install -Dm644 10-keel.issue "%{install-root}%{indep-libdir}/issue.d/10-keel.issue"
