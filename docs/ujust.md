# ujust recipes

Keel's `ujust` recipes live in `files/just/`. They follow the layout of
[projectbluefin/common](https://github.com/projectbluefin/common): the `ujust`
wrapper runs `just --justfile /usr/share/ublue-os/just/00-entry.just`, which
imports `60-custom.just`. Keel ships its own `60-custom.just`, which imports
the numbered `60-keel-*.just` files. All logic is in `files/just/lib/*.sh`
(shellcheck-clean). Recipe arguments reach the scripts as environment variables
(`$port`), never by text substitution into shell code.

Install target: `files/just/` to `/usr/share/ublue-os/just/` (including `lib/`).

## Rules shared by all recipes

- `set -euo pipefail`, strict argument validation, safe to re-run.
- When root is needed and the caller is not root, the recipe stops with
  exactly: ``This needs `sudo`! re-run with `sudo !!` or add `sudo` to the command manually.``
  The text is lowercase `re-run` by owner decision.
- Sysext installs verify sha256, refuse to merge unless the extension-release
  `SYSEXT_LEVEL` equals the host's `SYSEXT_LEVEL` in `/etc/os-release`, then run
  `systemd-sysext refresh`, then `systemd-sysusers`, `systemd-tmpfiles --create`,
  restart `systemd-sysctl`/`systemd-modules-load`, and enable the units.

## Sysext release asset naming

Defined once as `KEEL_SYSEXT_REPO` in `files/just/lib/keel-common.sh`.
Base: `https://github.com/HuntedRaven7/Keel/releases`. `<level>` is the host `SYSEXT_LEVEL`.

| Item | Name |
| --- | --- |
| Release tag | `sysext-<level>` (for example `sysext-26.08`) |
| Image | `<name>-<level>-<arch>.raw` (for example `keel-docker-26.08-x86_64.raw`) |
| Checksum | `<image>.sha256`, for example `keel-docker-26.08-x86_64.raw.sha256`, content `<hex>  <image>` |
| Download URL | `<base>/download/sysext-<level>/<image>` |
| Installed as | `/var/lib/extensions/<name>.raw` |
| Release metadata | image holds `/usr/lib/extension-release.d/extension-release.<name>` with `SYSEXT_LEVEL=<level>` |

`<name>` is one of `keel-docker`, `keel-k3s`, `keel-kubeadm`, `keel-tailscale`, `keel-netbird`. Recipe names stay short (`ujust docker`, `ujust kubernetes`, `ujust tailscale`, `ujust netbird`). The asset and checksum names match `scripts/ci/sysext-pack.sh` and `scripts/sysext/build.sh`.
Only sha256 is verified. The checksum is fetched from the same release as the
image, so it detects corruption but not a compromised release. Signature
verification (cosign keyless, or the Dakota-style scheme in
`files/sysext-catalog/sign_*.py`) is a planned follow-up and is not implemented.

## Recipes

| Recipe | Root | What it changes |
| --- | --- | --- |
| `ujust docker` | yes | Installs the `keel-docker` sysext, enables `docker.socket` and `containerd.service`, adds `$SUDO_USER` to the `docker` group. |
| `ujust docker-remove` | yes | Disables the units, deletes `/var/lib/extensions/keel-docker.raw`, refreshes. Keeps `/var/lib/docker` and group membership. |
| `ujust docker-rootless` | partly | Needs the Docker sysext. As root (via sudo) it only allocates subuid/subgid ranges for `$SUDO_USER`, then asks to be run again as that user. As the user it enables lingering and runs `dockerd-rootless-setuptool.sh install`. |
| `ujust kubernetes <k3s\|kubeadm>` | yes | Installs `keel-k3s` or `keel-kubeadm`. k3s enables and starts `k3s.service`. kubeadm enables and starts `keel-containerd.service` right after the merge and only enables `kubelet.service` (it crash-loops until `kubeadm init` or `kubeadm join`); no manual `systemctl enable --now keel-containerd` is needed. Refuses if the other flavor is installed. Warns when swap is active or Docker is installed (coexistence untested). |
| `ujust kubernetes-remove [k3s\|kubeadm\|all]` | yes | Removes the sysext; for kubeadm it also stops and disables `keel-containerd.service` and `kubelet.service`. Cluster state is left in place. Default `all`. |
| `ujust tailscale` / `tailscale-remove` | yes | Installs or removes the `keel-tailscale` sysext, enabling `tailscaled.service`. |
| `ujust netbird` / `netbird-remove` | yes | Same for `keel-netbird` and `netbird.service`. |
| `ujust nvidia-mok [cert.der]` | yes | Queues `mokutil --import` for the signing key. The default key is `/usr/share/keel/secure-boot/keel-nvidia-signing.der` (`nvidia_mok_key` in `60-keel-system.just`). If that default file is absent it prints `This is not the NVIDIA image (keel-nvidia); nothing to enroll.` and exits 1; a missing custom `.der` reports `certificate not found` instead. Skips when Secure Boot is off or the key is enrolled. Needs `mokutil`. Enrollment finishes in the MOK manager at next boot. |
| `ujust brew` | yes | Fetches Homebrew into `/home/linuxbrew/.linuxbrew`, owned by `$SUDO_USER`. Uses the image seed `/usr/share/bluefin/homebrew-seed` if present, otherwise `git clone --depth 1 --branch <tag> https://github.com/Homebrew/brew`, where `<tag>` is the pinned `KEEL_BREW_TAG` at the top of `files/just/lib/keel-brew.sh` (currently `7.0.22`, looked up 2026-12-22). Needs network and `git`. |
| `ujust update` (alias `upgrade`) | yes | Runs `uupd`, then checks `bootc status --json`. If a staged image differs from the booted one (compared by `imageDigest`), it prints ``A new OS image is staged. Reboot, then run `ujust sysext-update`.`` and exits 0 without touching sysexts. Otherwise it runs the `sysext-update` step. If `bootc` or `jq` is missing, it warns and skips the check. |
| `ujust sysext-update` | yes | Re-runs the install step for each installed Keel sysext, for the booted `SYSEXT_LEVEL`. A failure (for example no build for the level yet) is reported and makes the recipe exit non-zero. |
| `ujust sysext-status` | no | Prints host `SYSEXT_LEVEL`, `systemd-sysext status` and sha256 of installed Keel sysext files. |
| `ujust open-port <port> [tcp\|udp]` | yes | Writes `/etc/nftables.d/keel-port-<proto>-<port>.nft` containing `add element inet keel extra_<proto>_ports { <port> }`, checks `/usr/lib/keel/nftables.nft` with `nft --check`, reverts on failure, then runs `systemctl reload-or-restart keel-nftables.service`. |
| `ujust close-port <port> [tcp\|udp]` | yes | Removes that file and reloads. The unit's ruleset starts with `delete table inet keel`, so the reload drops the port. |

Ports must be decimal 1-65535 without leading zeros. Protocol defaults to `tcp`.

## Firewall layout (from PR #24, `docs/network.md`)

The port recipes use #24's layout: table `inet keel` with sets `extra_tcp_ports`
and `extra_udp_ports`, ruleset `/usr/lib/keel/nftables.nft` (ends with
`include "/etc/nftables.d/*.nft"`), loaded by `keel-nftables.service`. They do
not touch the distro `nftables.service` and do not assume `inet filter`. #24
does not name the files in `/etc/nftables.d/`; the `keel-port-<proto>-<port>.nft`
name is chosen here. `KEEL_NFT_RULESET` overrides the ruleset path for checks.
The generated files are verified with `nft -c` against a copy of #24's ruleset
(`tests/ujust/fixtures/keel.nft`).

## Updates and pins

`KEEL_BREW_TAG` in `files/just/lib/keel-brew.sh` pins Homebrew/brew. Renovate
(or a manual edit) should bump it; the assignment `KEEL_BREW_TAG="x.y.z"` is directly preceded by the comment
`# renovate: datasource=github-releases depName=Homebrew/brew`, which a
Renovate `customManagers` regex rule can match. That rule is still needed in the Renovate config.

## Tests

`tests/ujust/run.sh` runs the real recipes through `just` against a fake root
(`KEEL_ROOT`) with stubbed `systemctl`, `systemd-sysext`, `systemd-dissect`,
`curl`, `nft`, `bootc`, `mokutil`, `usermod`, `git` and others. The `nft -c` check
runs the real `nft` in an unprivileged user/net/mount namespace and is skipped
when that is unavailable. It does not touch the host
and does not test real systemd behavior.
