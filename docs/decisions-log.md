# Decisions log

Owner decisions, summarized. ADRs hold the detail. Status is a decision, not an implementation claim.

| Decision | Choice | Issue / ADR |
|---|---|---|
| Branch model | Default branch `testing`, plus `stable`. PRs target `testing`. `stable` only via promotion PR | [ADR 0004](adr/0004-testing-stable-branch-model.md), #2 |
| `:stable` | A copy of the tested `:testing` digest, not a rebuild. Dated tags and a stable Release still created | [ADR 0004](adr/0004-testing-stable-branch-model.md) |
| Sysext naming | `keel-` prefix: `keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`. Elements `elements/sysext/keel-*.bst` | [ADR 0005](adr/0005-sysext-host-version-matching.md) |
| Sysext matching and assets | Match on `SYSEXT_LEVEL`, not `VERSION_ID`. Tag `sysext-<level>`, asset `<extension>-<level>-<arch>.raw` plus `.raw.sha256`, `--latest=false` | [ADR 0005](adr/0005-sysext-host-version-matching.md), #5 |
| Sysext signing | Later. First stable: sha256 and `SYSEXT_LEVEL`. Then cosign keyless and optional dm-verity. Dakota's disposable keys rejected | [ADR 0008](adr/0008-sysext-signing.md), #33 |
| x86_64-v3, uutils, sudo-rs | Inherit Dakota's x86_64-v3. Keep uutils-coreutils and sudo-rs | [ADR 0009](adr/0009-x86-64-v3-and-uutils-sudo-rs.md) |
| Installer | debknife standalone ISO; no installer or first-user service in Keel | [ADR 0007](adr/0007-installer-tooling.md), #10 |
| Forward chain | Accept (details in network.md) | #9, network.md (in PR #24) |
| Docker published ports | Not filtered by the Keel firewall | #9, #15 |
| Factory `/etc` files | Factory `/etc` files decided (details in userland.md) | userland.md (in PR #24) |
| kubeadm container runtime | Own containerd | #18 |
| aarch64 | Later | #35 |
| Renovate `customManagers` | Renovate `customManagers` used | Renovate config, PR #1 |
