# Building sysexts

How Keel's Docker, Tailscale, NetBird, k3s and kubeadm sysexts are defined, built and checked.
Issues: #15 (Docker), #16 (rootless Docker), #19 (Tailscale), #20 (NetBird); epic #6.
Which sysexts exist for users, and the install flow, are in `docs/sysexts.md` (PR #23)
and `docs/ujust.md` (PR #25). This page is about the build side.

Kubernetes-specific choices (#17, #18, PR #28) are in `docs/sysexts-kubernetes.md`;
CI (#21) is not part of this: nothing here publishes anything to GitHub Releases yet.

## Layout

```
include/sysext-variables.yml   sysext-os-id, sysext-arch (sysext-level is in include/keel.yml)
include/sysext-release.yml     writes usr/lib/extension-release.d/extension-release.<name>
                               (<name> is keel-docker, keel-tailscale, keel-netbird,
                               keel-k3s or keel-kubeadm)
include/keel.yml               also holds the dest_unreach, docker_static and k8s_release source aliases
elements/sysext/
  keel-docker.bst              Docker Engine, containerd, runc, Compose, Buildx, rootless extras
  keel-tailscale.bst           tailscale, tailscaled
  keel-netbird.bst             netbird
  keel-k3s.bst                 k3s (PR #28)
  keel-kubeadm.bst             kubeadm and kubelet (PR #28)
files/docker/                  units, presets, sysusers, tmpfiles, modules-load, sysctl
files/tailscale/               tailscaled.service, preset
files/netbird/                 netbird.service, preset
scripts/sysext/build.sh        <name> (including the keel- prefix) -> <name>-<level>-<arch>.raw + .sha256
scripts/sysext/verify.sh       inspect an image or a checked-out tree
scripts/sysext/repart.d/       systemd-repart definitions for the unsigned image
```

An element installs only the application files and the extension-release file.
It has no runtime `depends:`, because checking the artifact out would then carry
that runtime into the sysext. The sysexts are static Go binaries, so they need
no libraries from the host.

## Release metadata

`include/sysext-release.yml` writes, for an element with `extension: NAME`:

```
ID=keel
SYSEXT_LEVEL=26.08
SYSEXT_ID=NAME
SYSEXT_VERSION_ID=<version of the shipped software>
ARCHITECTURE=x86-64            (arm64 on aarch64)
EXTENSION_RELOAD_MANAGER=1
```

| Key | Meaning | Who checks it |
| --- | --- | --- |
| `ID` | Must equal the host's `ID=` (`keel`, from `elements/keel/os-release.bst`). | `systemd-sysext` |
| `SYSEXT_LEVEL` | Must equal the host's `SYSEXT_LEVEL`. | `systemd-sysext`, and `ujust` (`check_level` in `files/just/lib/keel-common.sh`) before it merges |
| `SYSEXT_ID`, `SYSEXT_VERSION_ID` | Name and software version. | `verify.sh`, `ujust sysext-status` |
| `ARCHITECTURE` | `x86-64` or `arm64`. | `systemd-sysext` |
| `EXTENSION_RELOAD_MANAGER=1` | PID 1 reloads after a merge so it finds the new units. | `systemd-sysext` |

The file name must be `extension-release.<name>` with `<name>` equal to the image
name (`keel-docker`, `keel-tailscale`, `keel-netbird`, `keel-k3s`, `keel-kubeadm`). `systemd-sysext` requires it:
it reads `extension-release.<name>` for the image `<name>.raw`, and an image whose
file does not match is not merged. `ujust` installs the image as
`/var/lib/extensions/<name>.raw` and reads that exact file from it. The `keel-` prefix
is also what `build.sh` and `verify.sh` require; they reject names without it.

### SYSEXT_LEVEL

`sysext-level` is the project variable in `include/keel.yml` (`'26.08'`, added by PR #27).
`include/sysext-variables.yml` does not define its own. `elements/keel/os-release.bst`
writes the same variable as `SYSEXT_LEVEL` on the host, so host and extensions cannot
disagree. It follows the freedesktop-sdk branch that Dakota tracks, and
`just check-sysext-level` fails when they differ. To change it, edit `include/keel.yml`
only. `sysext-os-id` is `keel`, the `ID=` of `elements/keel/os-release.bst`.

## Building

`bst build` of an element takes seconds (it unpacks the pinned tarballs and
checks the version, nothing compiles). The image is then packed outside
BuildStream, as Dakota does:

```
# in the bst2 container, as `just bst` does
BST="just bst" scripts/sysext/build.sh --build keel-docker
# or with a local BuildStream that has the Dakota plugins
scripts/sysext/build.sh --build keel-tailscale
# from a tree you already checked out
scripts/sysext/build.sh --tree path/to/tree keel-netbird
```

Output in `.build-out/sysext/` (ignored by git): `keel-docker-26.08-x86_64.raw` and
`keel-docker-26.08-x86_64.raw.sha256` (`<hex>  <file>`). This is the naming in
`docs/ujust.md` (release tag `sysext-<level>`, asset `<name>-<level>-<arch>.raw`,
with `<name>` = `keel-docker`, `keel-tailscale`, `keel-netbird`, `keel-k3s` or
`keel-kubeadm`). `build.sh` takes `<name>` already including the `keel-` prefix.

`build.sh` runs `systemd-repart --offline=yes` as a normal user with
`mkfs.erofs` (zstd). The image is a GPT disk with an EROFS root partition and a
dm-verity hash partition (`scripts/sysext/repart.d/`, the same as systemd's
built-in `--make-ddi=sysext` without the signature partition). With
`SOURCE_DATE_EPOCH` fixed (default 0) and a seed derived from name, level, arch
and version, the same inputs give the same image and the same sha256.

Signing is a later step (ADR 0008, issue #33) and is not implemented. The design hook
is `VERITY_KEY` and `VERITY_CERT` in `build.sh`, both optional: when both are set it
uses `--make-ddi=sysext` and signs the root hash; otherwise the image is unsigned.
Hosts would need the certificate under `/usr/lib/verity.d/`, which Keel does not ship,
and no key handling is in the repository. Until then Keel verifies only the sha256.

### Checking an image

```
scripts/sysext/verify.sh keel-docker-26.08-x86_64.raw
scripts/sysext/verify.sh --name keel-docker --level 26.08 --arch x86_64 path/to/tree
```

It reads the image without root (`sfdisk`, `dump.erofs`, `veritysetup`) and checks:
the extension-release file and every key above against the file name and
`ID=keel` (the name must start with `keel-`); that content is only below `usr/` and `opt/`; that every unit with an
`[Install]` section has a `disable` preset in the image and no `.wants` link
enables anything; that the `.sha256` file matches; and that the dm-verity hash
tree verifies against the partition UUIDs; and that the image holds no
`newuidmap` or `newgidmap` (see Rootless Docker). Without `dump.erofs` it falls back to
`systemd-dissect --copy-from` (root) for the release file only.

## What the sysexts contain

All units are disabled by a preset shipped in the sysext. `ujust <name>` enables them (the recipe is `ujust docker`, the image `keel-docker`).
`systemd-sysext` does not apply presets, so a merged unit is also off simply because
nothing links it; the preset keeps it off after `systemctl preset-all`.

### Docker (`keel-docker`, #15)

Pinned official static releases (sha256 in the element):

| Part | Version | Source |
| --- | --- | --- |
| Docker Engine, CLI, containerd, runc, docker-init, docker-proxy | 29.10.2 | `download.docker.com/linux/static/stable/<arch>/docker-29.10.2.tgz` |
| rootlesskit, `dockerd-rootless.sh`, `dockerd-rootless-setuptool.sh` | from 29.10.2 | `docker-rootless-extras-29.10.2.tgz` |
| Docker Compose | v5.8.1 | `github.com/docker/compose` release asset |
| Docker Buildx | v0.39.1 | `github.com/docker/buildx` release asset |

Installed to `/usr/bin` and `/usr/libexec/docker/cli-plugins/`. Units in
`/usr/lib/systemd/system`:

- `docker.socket`: `/run/docker.sock`, mode 0660, group `docker`.
- `docker.service`: `dockerd -H fd:// --containerd=/run/containerd/containerd.sock --firewall-backend=nftables`.
- `containerd.service`.
- `keel-docker-setup.service`: a oneshot that docker.socket, docker.service and
  containerd.service require. It runs `systemd-sysusers` (group `docker`),
  `systemd-tmpfiles` (`/var/lib/docker`), `systemd-modules-load` (`overlay`,
  `br_netfilter`) from the extension's own files. `systemd-sysusers` and
  `modules-load` are not
  ordered after `systemd-sysext.service`, so without it a reboot with Docker
  already installed would start the socket before the group exists. Dakota solves
  the same problem with `dakota-developer-experience.service`.
  `ujust docker` also applies these once, right after the merge.

Differences from Dakota's `files/docker/`: the setup unit; `docker.service`
requires it; `/usr/bin/kill` instead of `/bin/kill`; the `modprobe overlay` line is
dropped from `containerd.service` (the setup unit loads it); IPv6 forwarding
(`net.ipv6.conf.all.forwarding`) is not enabled: it would turn off router
advertisements on the host's interfaces. IPv4 forwarding is not set by this sysext
either: the base image owns `net.ipv4.ip_forward` as the single source
(`90-keel-sysctl.conf`, PR #24).

**Coexistence with Podman.** Docker listens on `/run/docker.sock`, keeps data in
`/var/lib/docker` and `/var/lib/containerd` and bridges on `docker0`. Podman uses
`/run/podman/podman.sock`, `/var/lib/containers` and its own netavark bridge. The
host has `crun`; the sysext adds `runc` and `containerd`, which the host does not
have, so nothing is shadowed by the merge. Not tested at run time.

**Daemon configuration.** The sysext ships no `/etc/docker/daemon.json`. CDI (Container
Device Interface) support is on by default in Docker 29, so nothing has to be set for it.

**Firewall (from reading PR #24's ruleset, not tested; no Keel firewall rules are added).** `--firewall-backend=nftables`
makes Docker manage its own nftables tables, so it needs no iptables front end and
Keel's table `inet keel` is not edited. A published port is DNATed in prerouting and
then goes through the forward hook, where `inet keel` has policy `accept`; the `input`
chain (policy `drop`, SSH and mDNS open) never sees it. So a published port is
reachable from the network without `ujust open-port`. To keep a port local, publish it
on loopback (`-p 127.0.0.1:8080:80`). Containers that talk to a service on the host
itself go through `input` and are dropped unless a port is opened, as with Podman.

### Rootless Docker (#16)

The Docker sysext carries what `ujust docker-rootless` calls: `dockerd-rootless-setuptool.sh`
and `dockerd-rootless.sh` and `rootlesskit` in `/usr/bin`, plus a user unit
`/usr/lib/systemd/user/docker.service` (disabled by a user preset). The setuptool
writes its own unit to `~/.config/systemd/user/docker.service`, which takes
precedence; the shipped one is the same unit with the sysext's paths, so
`systemctl --user enable --now docker` also works without the tool.

What the host provides (all in the Keel image; none are in the sysext):

| Need | From |
| --- | --- |
| `newuidmap`, `newgidmap` | shadow (`freedesktop-sdk.bst:components/shadow.bst`). The base image gives both `cap_setuid,cap_setgid=ep` file capabilities (`elements/keel/capabilities.bst`, PR #27), as Podman rootless needs. The sysext ships neither, and `verify.sh` fails if an image contains them. Check the built base image with `just check-caps`. |
| `iptables` command (the setuptool checks for it and fails without it, unless run with `--skip-iptables`; `ujust docker-rootless` does not pass that) | `freedesktop-sdk.bst:components/iptables.bst`, nft-based |
| a rootlesskit network driver | `pasta` from `components/passt.bst` (autodetected; slirp4netns is not packaged in freedesktop-sdk). Without it rootlesskit v3 falls back to its built-in `gvisor-tap-vsock`. To choose, add `Environment=DOCKERD_ROOTLESS_ROOTLESSKIT_NET=gvisor-tap-vsock` in a user drop-in. |
| subuid and subgid ranges | `ujust docker-rootless` adds `100000-165535` for the user with `usermod`. By hand: `sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 USER`. |
| lingering, so the daemon survives logout | `ujust docker-rootless` runs `loginctl enable-linger` |

The rootless daemon uses `$XDG_RUNTIME_DIR/docker.sock` and `~/.local/share/docker`,
so it does not clash with the rootful `/run/docker.sock` or with Podman's rootless
socket in the same directory (`podman/podman.sock`). The tool creates a `rootless`
docker CLI context and selects it. Ports below 1024 need
`net.ipv4.ip_unprivileged_port_start`, which Keel does not change.

### Tailscale (`keel-tailscale`, #19)

`tailscale` and `tailscaled` from `pkgs.tailscale.com/stable` (1.106.6, sha256 equal to
the `.sha256` files published there). `tailscaled.service` is based on the unit in the
tarball with `/usr/bin` paths. Dakota's sysext removes the `[Install]` section and
`ujust tailscale` runs `systemctl enable --now tailscaled.service`, which fails without
one, so this unit keeps it and the preset disables it. Settings: `/etc/default/tailscaled`
(`PORT`, `FLAGS`, optional file). State in `/var/lib/tailscale`. Subnet routing or exit
node use needs `net.ipv4.ip_forward = 1`, which the base image sets
(`90-keel-sysctl.conf`, PR #24).

### NetBird (`keel-netbird`, #20)

The `netbird` client from the GitHub release (0.85.2): no UI, no server, no enrollment
scripts, as in Dakota. `netbird.service` is Dakota's with three changes: an `[Install]`
section (same reason as Tailscale), `--log-file console` so logs go to the journal
instead of `/var/log/netbird/client.log`, and `Restart=always` with `StateDirectory`.
The disable preset keeps it off.

## Pins and bumping

Everything is pinned by sha256 in the element; no mutable references. To bump:
change the version variable, the URLs and the `ref` values for both architectures.
Where a `ref` comes from:

| Part | Checksum source |
| --- | --- |
| Docker, rootless extras | none published by Docker; hash the downloaded tarball (the x86_64 Docker tarball equals Dakota's pin, `6813af07…`) |
| Compose, Buildx | `checksums.txt` of the release |
| Tailscale | `<tarball>.sha256` next to it on pkgs.tailscale.com |
| NetBird | `netbird_<version>_checksums.txt` of the release |

All refs in the elements were checked against those sources on 2026-12-22. Latest
upstream at that date: Docker 29.10.2, Compose v5.8.1, Buildx v0.39.1, NetBird 0.85.2,
rootlesskit 3.4.0 (bundled in the Docker extras tarball). Tailscale's GitHub tag is
1.106.7, but `pkgs.tailscale.com/stable` still serves 1.106.6, which is the pinned one.
Each element's build fails when the unpacked binary reports another version than the
variable.

`dest_unreach`, `docker_static` and `k8s_release` are not aliases at the Dakota pin,
so `include/keel.yml` defines them. `github_files` and `tailscale_pkgs` come from
Dakota's `include/aliases.yml`.

## Validation done

On x86_64, with BuildStream 2.8.2 in the bst2 container and the overlay directories of
PRs #24, #25, #26 and #28 in a scratch copy:

- `bst show` resolves all five elements for x86_64 and aarch64.
- `bst build` of the three core elements succeeds on x86_64 (unpack, version check, install).
- `scripts/sysext/build.sh` packed each into an image (docker 118 MiB, tailscale 40 MiB,
  netbird 16 MiB); a second build gave a byte-identical image; the signed path
  (`VERITY_KEY`/`VERITY_CERT` with a throwaway key) also works.
- `verify.sh` passes on the images and fails on a wrong level, a wrong `ID`, a wrong
  architecture, content outside `usr/`, a missing preset, a `.wants` link and a changed
  image.
- `systemd-analyze verify` on all units against a copy of the host's unit tree, and
  `systemd-sysusers --dry-run`, `systemd-tmpfiles --dry-run` on the config files.
- `shellcheck` on both scripts.

Not done: any `bst build` for aarch64; booting or merging an image
(`systemd-sysext merge` needs root and a loop device); starting Docker, containerd,
`tailscaled` or `netbird`; `ujust docker-rootless` end to end; Podman and Docker side by
side; the nftables interaction. CI that does these is #21.

## Credits

The Docker element and unit files are adapted from
[projectbluefin/dakota](https://github.com/projectbluefin/dakota) PR #2206
(`elements/bluefin/docker.bst`, `files/docker/*`, `include/sysext-release.yml`,
`include/sysext-variables.yml`, `files/sysext-catalog/netbird.service`, the repart
options from `files/sysext-catalog/build.py`), commit
`b7ff4924e5596eca9f7ccf72d14ab23388483897`, MIT License, Copyright (c) 2018 the
project-bluefin developers. The Tailscale unit is based on the one in Tailscale's
static tarball (BSD-3-Clause).

```
MIT License

Copyright (c) 2018 the project-bluefin developers

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

The upstream binaries (Docker, containerd, runc, rootlesskit, Compose, Buildx: Apache-2.0;
Tailscale: BSD-3-Clause; NetBird: BSD-3-Clause for the client, AGPL-3.0 for the server
and management code, whose texts are installed under `/usr/share/licenses/keel-netbird/`)
are used unmodified.
