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
  (issue #11 spells it "Re-run"; this text follows the task instruction.)
- Sysext installs verify sha256, refuse to merge unless the extension-release
  `SYSEXT_LEVEL` equals the host's `SYSEXT_LEVEL` in `/etc/os-release`, then run
  `systemd-sysext refresh`, then `systemd-sysusers`, `systemd-tmpfiles --create`,
  restart `systemd-sysctl`/`systemd-modules-load`, and enable the units.

## PROPOSED sysext release asset naming

Not final. Defined once as `KEEL_SYSEXT_REPO` in `files/just/lib/keel-common.sh`.
Base: `https://github.com/HuntedRaven7/Keel/releases`. `<level>` is the host `SYSEXT_LEVEL`.

| Item | Name |
| --- | --- |
| Release tag | `sysext-<level>` (for example `sysext-26.08`) |
| Image | `<name>-<level>-<arch>.raw` (for example `docker-26.08-x86_64.raw`) |
| Checksum | `<image>.sha256`, content `<hex>  <image>` |
| Download URL | `<base>/download/sysext-<level>/<image>` |
| Installed as | `/var/lib/extensions/<name>.raw` |
| Release metadata | image holds `/usr/lib/extension-release.d/extension-release.<name>` with `SYSEXT_LEVEL=<level>` |

`<name>` is one of `docker`, `k3s`, `kubeadm`, `tailscale`, `netbird`.
No signature is part of the proposal yet: only sha256 is verified. The checksum
is fetched from the same release as the image, so it detects corruption but not a
compromised release. A signature scheme (for example the one in Dakota's
`files/sysext-catalog/sign_*.py`) is an open decision.

## Recipes

| Recipe | Root | What it changes |
| --- | --- | --- |
| `ujust docker` | yes | Installs the `docker` sysext, enables `docker.socket` and `containerd.service`, adds `$SUDO_USER` to the `docker` group. |
| `ujust docker-remove` | yes | Disables the units, deletes `/var/lib/extensions/docker.raw`, refreshes. Keeps `/var/lib/docker` and group membership. |
| `ujust docker-rootless` | partly | Needs the Docker sysext. As root (via sudo) it only allocates subuid/subgid ranges for `$SUDO_USER`, then asks to be run again as that user. As the user it enables lingering and runs `dockerd-rootless-setuptool.sh install`. |
| `ujust kubernetes <k3s\|kubeadm>` | yes | Installs the flavor and enables its unit (`k3s.service`, or `kubelet.service` enabled but not started). Refuses if the other flavor is installed. Warns when swap is active or Docker is installed (coexistence untested). |
| `ujust kubernetes-remove [k3s\|kubeadm\|all]` | yes | Removes the sysext. Cluster state is left in place. Default `all`. |
| `ujust tailscale` / `tailscale-remove` | yes | Installs or removes the `tailscale` sysext, enabling `tailscaled.service`. |
| `ujust netbird` / `netbird-remove` | yes | Same for `netbird` and `netbird.service`. |
| `ujust nvidia-mok [cert.der]` | yes | Queues `mokutil --import` for the signing key (default `/etc/pki/akmods/certs/akmods-ublue.der`, PROPOSED). Skips when Secure Boot is off or the key is enrolled. Needs `mokutil`. Enrollment finishes in the MOK manager at next boot. |
| `ujust brew` | yes | Fetches Homebrew into `/home/linuxbrew/.linuxbrew`, owned by `$SUDO_USER`. Uses the image seed `/usr/share/bluefin/homebrew-seed` if present, otherwise `git clone https://github.com/Homebrew/brew`. Needs network and `git`. |
| `ujust update` (alias `upgrade`) | yes | Runs `uupd`, then re-runs the install step for each installed Keel sysext. A sysext failure (for example no build for a new level yet) is reported and makes the recipe exit non-zero. |
| `ujust sysext-status` | no | Prints host `SYSEXT_LEVEL`, `systemd-sysext status` and sha256 of installed Keel sysext files. |
| `ujust open-port <port> [tcp\|udp]` | yes | Writes `/etc/nftables.d/keel-port-<proto>-<port>.nft` (`add rule inet filter input <proto> dport <port> accept`), checks `/etc/nftables.conf` with `nft --check`, reverts on failure, then runs `systemctl reload-or-restart nftables.service`. |
| `ujust close-port <port> [tcp\|udp]` | yes | Removes that file and reloads. |

Ports must be decimal 1-65535 without leading zeros. Protocol defaults to `tcp`.
The nftables family, table and chain default to `inet filter input` and can be
overridden with `KEEL_NFT_FAMILY`, `KEEL_NFT_TABLE`, `KEEL_NFT_CHAIN`;
`KEEL_NFT_CONF` overrides the main config path. These are PROPOSED until the
firewall ruleset (#9) exists, and `/etc/nftables.conf` must include
`/etc/nftables.d/*.nft`.

## Tests

`tests/ujust/run.sh` runs the real recipes through `just` against a fake root
(`KEEL_ROOT`) with stubbed `systemctl`, `systemd-sysext`, `systemd-dissect`,
`curl`, `nft`, `mokutil`, `usermod`, `git` and others. It does not touch the host
and does not test real systemd behavior.
