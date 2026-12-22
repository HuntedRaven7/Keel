# Base image

Keel is built from source with BuildStream on top of [Dakota](https://github.com/projectbluefin/dakota)
(projectbluefin/dakota), which in turn builds on freedesktop-sdk and gnome-build-meta.
The image is a bootc OCI image, `ghcr.io/huntedraven7/keel`, for x86_64 and aarch64.
This page covers issue #3. CI (#4), NVIDIA (#7), ZFS (#8) and sysexts (#15 to #21) are not part of it.

## Layout

```
project.conf               BuildStream project; includes include/keel.yml
include/keel.yml           image name, owner, title, URLs, sysext-level (one place)
elements/
  dakota.bst               junction to Dakota, pinned (see "Bumping the pin")
  freedesktop-sdk.bst      link to Dakota's freedesktop-sdk junction
  gnome-build-meta.bst     link to Dakota's gnome-build-meta junction
  keel/
    deps.bst               everything in the image (the stack to edit)
    base.bst               headless OS foundation, picked from Dakota's stacks
    packages.bst           server packages (network, hardware, userland, podman, uupd)
    hardware.bst           installs files/hardware        (PR #24, issue #8)
    network.bst            installs files/network         (PR #24, issue #9)
    userland.bst           installs files/userland        (PR #24, issue #12)
    just.bst               installs files/just            (PR #25, issue #11)
    firstboot.bst          installs installer/firstboot and its preset (PR #26, issue #10)
    capabilities.bst       file capabilities for newuidmap and newgidmap
    extra.bst              empty extension point (see below)
    os-release.bst         Keel os-release; replaces Dakota's oci/os-release.bst
  oci/
    keel.bst               THE TARGET: keel-base plus Dakota's boot layer
    keel-base.bst          root file system -> OCI image (Dakota's oci/bluefin-base.bst)
    layers/keel-stack.bst  keel/deps.bst plus os-release and the bootc layout
    layers/keel.bst        compose of the stack (drops devel, debug)
    layers/init-scripts.bst integration commands
    chunkah/keel.bst       file ownership for chunkah (rechunking)
NOTICE                     third-party notices (Dakota, bst-image-template, Butterknife credit)
Containerfile              post-process: os-release date, labels, squash
Justfile                   build, export, chunkify, lint, check, run-vm
buildstream-ci.conf        BuildStream user config for CI and large local builds
```

The overlay elements use `kind: local` sources that point at directories owned by other
pull requests (`files/hardware`, `files/network`, `files/userland`, `files/just`,
`installer/firstboot`). `bst show` fails with "Specified path ... does not exist" until
those are merged. Merge #24, #25 and #26 before this PR, or rebase on them.

## How the image is assembled

1. `bst build oci/keel.bst` builds the OS root file system (`oci/layers/keel.bst`), turns it
   into an OCI layout (`oci/keel-base.bst`, Dakota's post-install steps in the same order),
   then appends Dakota's boot layer (kernel, modules, initramfs) as one top layer
   (`oci/keel.bst`).
2. `just export` checks that OCI layout out, loads it into root's podman store and runs the
   `Containerfile` over it with `--squash-all`.
3. `just chunkify` rechunks the squashed image into one layer per component with chunkah
   (via `tuna-os/bst-ci`'s `chunkify.sh`, pinned in the Justfile). Rechunking is what makes OTA
   updates small deltas. It needs the ownership manifest from step 1, which is why it is a
   Justfile recipe next to BuildStream and not a `RUN` line in the Containerfile.
4. `just lint` runs `bootc container lint` on the result.

The `Containerfile` writes the build date into `/usr/lib/os-release` (keeping the mtimes
chunkah relies on) and sets the `org.opencontainers.image.*` labels. `created` and `revision`
are added by `just export` as `--label` flags when `OCI_IMAGE_CREATED` and
`OCI_IMAGE_REVISION` are set (CI sets them). It installs no packages.

### Justfile recipes

| Recipe | What it does | Needs |
| --- | --- | --- |
| `just check` | `bst show oci/keel.bst`: resolves the whole graph, builds nothing | podman, network |
| `just check-sysext-level` | `sysext-level` equals Dakota's freedesktop-sdk branch (`just check` runs it) | a prior `just check` |
| `just check-caps` | `newuidmap` and `newgidmap` hold `cap_setuid,cap_setgid=ep` in the exported image | podman, sudo, python3 |
| `just check-cache` | counts and lists the elements no public cache has | podman, network |
| `just bst <args>` | any `bst` command in the pinned bst2 container | podman |
| `just build` | `bst build` then `export` | podman, sudo, about 80 GB disk |
| `just export` | OCI layout to `localhost/keel:latest` (Containerfile step) | podman, sudo |
| `just chunkify` | rechunk with chunkah | podman, sudo, git |
| `just lint` | `bootc container lint` | podman, sudo |
| `just update-dakota` | move the Dakota pin to the newest green commit | gh, curl |
| `just dakota-tools` | fetch Dakota's `ownership_metadata.py` and fakecap source for the pinned commit | curl |
| `just run-vm <qcow2>` | boot a disk image in QEMU with UEFI (optional) | qemu, OVMF |
| `just clean` | remove build outputs | |

Environment knobs: `BUILD_IMAGE_NAME`, `BUILD_IMAGE_TAG`, `BST_TARGET`, `BST2_IMAGE`,
`BST_FLAGS`, `EXPORT_DROP_BST_CACHE` (`1` removes `${HOME}/.cache/buildstream` in
`just export` before the squash, for CI runners short on disk), `OCI_IMAGE_CREATED`,
`OCI_IMAGE_REVISION`, `OCI_IMAGE_VERSION`.
CI should use `BST_FLAGS="--no-interactive --config /src/buildstream-ci.conf"`.

## Why Keel does not trim Dakota's own image stack

Dakota's `oci/layers/bluefin-stack.bst` depends on `bluefin/deps.bst`, which depends on
gnome-build-meta's `gnomeos-deps/deps.bst`. That pulls in GNOME Shell, Mutter, GDM, the GTK
platform libraries, PipeWire, printing, input methods and fonts. A BuildStream stack cannot
subtract a dependency, so Keel cannot junction Dakota and remove those pieces. Instead
`keel/base.bst` and `keel/packages.bst` list the wanted elements one by one, taken from
Dakota, gnome-build-meta and freedesktop-sdk. Every listed element keeps Dakota's cache key.
This is the approach of `examples/desktops/explicit-base` in tuna-os/bst-image-template.

Result, at the current pin, from `bst show` and `bst artifact show --deps all oci/keel.bst`:
573 elements in the whole graph (build dependencies included) and 307 in the runtime closure
of `keel/deps.bst` (`bst show --deps run`). The elements that no public cache has are Keel's own
stacks and overlays, and Dakota's boot layer and initramfs (the Keel os-release changes their
cache key; they assemble but nothing in them compiles). "What was and was not validated" has
the counts. The kernel is not rebuilt.
The runtime closure contains no GNOME Shell, Mutter, GDM, GTK, PipeWire, Mesa, CUPS or
Flatpak element. Some desktop-flavoured libraries are still in the runtime closure (cairo, pango, X11 client
libraries, libimobiledevice, upower, fontconfig). They arrive through runtime dependencies of elements
Keel keeps (not traced library by library; `fwupd` and `NetworkManager` are the likely sources).

### Taken from Dakota and kept

`bluefin/uupd`, `bluefin/common` (as a runtime dependency of `uupd`; see below),
`bluefin/bootc-install-config`, `bluefin/efibootmgr`, `bluefin/udev-groups`,
`bluefin/kexec-disable`, `bluefin/bindmounts`, `bluefin/uutils-coreutils`, `bluefin/sudo-rs`,
`bluefin/password-auth`, `bluefin/network`, `bluefin/networkmanager-polkit`, `bluefin/lm-sensors`,
the bootc elements, `useradd-default`, `sudo`, and Dakota's boot layer
(`oci/layers/boot.bst`: kernel, modules, initramfs, Secure Boot pieces).

`bluefin/common` is the exception to "no desktop". It provides `ujust`, `00-entry.just`, the
`uupd` service units and `/etc/containers/policy.json`, and it also ships GNOME schema
overrides, wallpapers, dconf defaults, Firefox/Flatpak settings and two profile.d hooks
(`uwelcome.sh`, `ublue-fastfetch.sh`). On a headless image those files are inert, but they are
there. Splitting `common` is out of scope; see "Decisions".

### Left out on purpose (desktop or workstation)

GNOME Shell, Mutter, GDM, `meta-gnome-core-*`, `sdk-platform` (GTK, libadwaita, WebKit),
xdg-desktop-portal and Flatpak config, PipeWire and WirePlumber, CUPS and printer drivers,
IBus input methods, fonts, Plymouth theme, fprintd, oo7 keyring, gvfs, power-profiles-daemon,
Orca, Ghostty, Distrobox and Toolbox, libvirt/QEMU (`bluefin/virtualization`), Incus, Tailscale
(a sysext, #19), Homebrew toolchain and seed (on demand through `ujust brew`, #12),
firewalld (Keel uses its own nftables unit), kmscon, snapd, steam-devices, the gaming stack,
the swapfile and zswap elements (Keel ships no zram or swap, see #8), and Dakota's welcome and
MOTD tools (`uwelcome`, `umotd`; Keel ships `files/userland` motd and issue).

## Bumping the pin

`elements/dakota.bst` pins Dakota by commit. The pin must be a commit whose `build.yml` push
run on Dakota's `testing` branch succeeded, because that run filled
`cache.projectbluefin.io`; Dakota's elements then download instead of compiling.

```sh
just update-dakota      # rewrites url and ref in elements/dakota.bst
just check              # does the graph still resolve?
just check-cache        # how much would build?
```

By hand: take the newest successful run's `head_sha`, put it in the `url`
(`.../archive/<sha>.tar.gz`), and set `ref` to `curl -fsSL <url> | sha256sum`.
Only `url` and `ref` change, so a Renovate custom regex manager (datasource `github-tags` or
`git-refs` on `projectbluefin/dakota`, branch `testing`, `currentDigest` from the `archive/<sha>`
part of the URL) can open the bump; the `ref` checksum then needs a post-upgrade task or the
`update-dakota` recipe. This repository does not configure Renovate yet.

After every bump, compare these Dakota files with Keel's copies, because Keel repeats parts
of them and nothing fails if they drift:

| Dakota file (at the new pin) | Keel copy |
| --- | --- |
| `elements/oci/bluefin-base.bst` | `elements/oci/keel-base.bst` (post-install steps and their order) |
| `elements/oci/bluefin.bst` | `elements/oci/keel.bst` (boot layer append, `--allow-prefix` and `--require-base-path` lists) |
| `elements/oci/layers/bluefin-stack.bst` | `elements/oci/layers/keel-stack.bst` (integration commands) |
| `elements/oci/layers/bluefin.bst` | `elements/oci/layers/keel.bst` |
| `elements/oci/chunkah/bluefin.bst` | `elements/oci/chunkah/keel.bst` |
| `elements/bluefin/deps.bst` and gnome-build-meta `gnomeos-deps/deps.bst` | `elements/keel/base.bst`, `packages.bst` (renamed or removed elements) |
| `include/os-release.yml` | `elements/keel/os-release.bst` |
| `project.conf` (plugins, options, `x86_64_v3`) | `project.conf` |

The `junction` also carries Dakota's `oci/os-release.bst` override, `arch` option and nothing else.
Do not add other junction options or overrides: they change cache keys for everything below them.

## Package to element mapping

Names in `files/*/packages.txt` (PR #24) are Fedora-style. "MISSING" means no element exists in
Dakota, gnome-build-meta, freedesktop-sdk or freedesktop-sdk-extra at the pin. Keel does not
invent a package for them.

### Network (`files/network/packages.txt`)

| Package | Element | Note |
| --- | --- | --- |
| NetworkManager | `gnome-build-meta.bst:core-deps/NetworkManager.bst` | `nmcli` included |
| NetworkManager-wifi | same element, plus `components/wpa-supplicant.bst`, `gnomeos-deps/wpa-supplicant-config.bst` | Wi-Fi is the build default; not tested on hardware |
| NetworkManager-wwan, ModemManager | `components/modemmanager.bst` | a runtime dependency of the NetworkManager element |
| NetworkManager-tui (`nmtui`) | **MISSING** | gnome-build-meta builds NetworkManager with `-Dnmtui=false` |
| wpa_supplicant | `components/wpa-supplicant.bst` | |
| systemd-resolved | `core-deps/systemd.bst` (via `components/systemd.bst`), `vm/config/resolved.bst` | part of systemd; unit enabled by `10-keel-network.preset` |
| nftables | `components/nftables.bst` | |
| iptables | `components/iptables.bst` | nft-backed, see "iptables" below |
| ethtool | `keel/ethtool.bst` | 7.2, see "Kubernetes node tools" |
| socat | `keel/socat.bst` | 1.8.1.3 |
| conntrack-tools | `keel/conntrack-tools.bst` | 1.4.9: `conntrack`, `conntrackd`, `nfct`; depends on `keel/libnetfilter-conntrack.bst`, `keel/libnfnetlink.bst` |
| openssh, -server, -clients | `components/openssh-systemd.bst` | `sshd.service` and sysusers entry |

### Hardware (`files/hardware/packages.txt`)

| Package | Element | Note |
| --- | --- | --- |
| fwupd | `gnome-build-meta.bst:core-deps/fwupd.bst` | |
| smartmontools | `freedesktop-sdk-extra.bst:components/smartmontools.bst` | not in Dakota's cache; compiles |
| lm_sensors | `dakota.bst:bluefin/lm-sensors.bst` | |
| ethtool | `keel/ethtool.bst` | listed under Network too |
| pciutils | `components/pciutils.bst` | |
| usbutils | `components/usbutils.bst` | |
| nvme-cli | `freedesktop-sdk-extra.bst:components/nvme-cli.bst` | |
| linux-firmware | `components/linux-firmware.bst` | |
| microcode | `gnome-build-meta.bst:gnomeos-deps/microcode.bst` | x86_64 only; no aarch64 equivalent |
| thermald | `gnome-build-meta.bst:gnomeos-deps/thermald.bst` | x86_64 only (Intel) |
| irqbalance | **MISSING** | not enabled: #24 removed it from the preset until an element exists (#38) |
| tuned | **MISSING** | not enabled (#38). `keel-tuned.conf` (tmpfiles) still seeds `/etc/tuned`, which nothing reads yet |
| chrony | **MISSING** | not enabled (#38). Time sync is `systemd-timesyncd`, which the systemd element builds (see "Time sync") |
| mdadm | `components/mdadm.bst` | |

### Userland (`files/userland/packages.txt`)

| Package | Element |
| --- | --- |
| bash | `bootstrap/bash.bst` (through `public-stacks/runtime-gnu.bst`) |
| bash-completion | `components/bash-completion.bst`, `components/bash-config.bst` |
| git | `components/git.bst` |
| curl | `components/curl.bst` |
| wget | `components/wget2.bst` (installs a `wget` symlink) |
| vim, nano | `components/vim.bst`, `components/nano.bst`, `gnomeos-deps/nano-default-editor.bst` |
| jq, rsync | `components/jq.bst`, `components/rsync.bst` |
| zip, tar, gzip, xz, less, strace | `components/zip.bst`, `tar.bst`, `gzip.bst`, `xz.bst`, `less.bst`, `strace.bst` |
| iproute, iputils | `components/iproute2.bst`, `components/iputils.bst` |
| procps-ng | `components/procps.bst` |
| man-db | `components/man-db.bst` |
| sudo | `dakota.bst:bluefin/sudo-rs.bst` (Dakota's choice), `vm/config/sudo.bst` |
| podman | `components/podman.bst`, `containers-common.bst`, `skopeo.bst` |
| tmux | **MISSING** |
| btop | **MISSING** |
| unzip | **MISSING** |
| lsof | **MISSING** |
| bind-utils (`dig`) | **MISSING** |
| mtr | **MISSING** |
| traceroute | **MISSING** |
| tcpdump | **MISSING** (only the libpcap library exists) |
| psmisc | **MISSING** |
| tree | **MISSING** |

### Other items from the task

| Item | Element |
| --- | --- |
| uupd | `dakota.bst:bluefin/uupd.bst` (units and config from `bluefin/common.bst`) |
| bootc | `gnome-build-meta.bst:gnomeos-deps/bootc.bst` (Dakota overrides it to a newer bootc), `oci/integration/bootc-config.bst` |
| ujust | `bluefin/common.bst` (wrapper, `00-entry.just`), `freedesktop-sdk-extra.bst:components/just.bst`, Keel recipes from `keel/just.bst` |
| firewall units | `keel/network.bst` (`keel-nftables.service`, `/usr/lib/keel/nftables.nft`) |
| lid and sleep config | `keel/hardware.bst` (`logind.conf.d` drop-in, four sleep targets masked) |
| first-boot user service | `keel/firstboot.bst` |

The MISSING list, in one place (issue #38 tracks the elements): `NetworkManager-tui` (nmtui),
`irqbalance`, `tuned`, `chrony`, `tmux`, `btop`,
`unzip`, `lsof`, `bind-utils` (dig), `mtr`, `traceroute`, `tcpdump`, `psmisc`, `tree`.
A search of freedesktop-sdk, gnome-build-meta, freedesktop-sdk-extra and Dakota at the pin
found no element for any of them.

Every MISSING package needs a new BuildStream element (and a reviewer to accept the build
cost) or a different source. The shell-only tools (tmux, btop, lsof, tree, psmisc, unzip,
mtr, traceroute, dig, tcpdump) are small autotools or meson packages. Until then
`ujust brew` (#12) can supply several of them on demand.

### Kubernetes node tools

`kubeadm init phase preflight`, the CNI portmap and firewall plugins and kube-proxy need
`socat`, `conntrack` and `ethtool` (issue #38, partly). freedesktop-sdk, gnome-build-meta,
freedesktop-sdk-extra and Dakota have no element for them at the pin, so Keel carries them
under `elements/keel/`. All sources are release tarballs with a sha256 `ref`.
`iptables` and `libmnl` are reused from freedesktop-sdk; `libtirpc` and `openssl` are
freedesktop-sdk dependencies of the new elements.

| Element | Version | Source and checksum origin |
| --- | --- | --- |
| `keel/socat.bst` | 1.8.1.3 | dest-unreach.org (alias `dest_unreach` in `include/keel.yml`, http because the site's certificate is self-signed). Upstream publishes no checksum; the value is the tarball's sha256, the same as Homebrew's |
| `keel/conntrack-tools.bst` | 1.4.9 | netfilter.org, upstream `.sha256sum`. Built without cthelper, cttimeout and systemd |
| `keel/libnetfilter-conntrack.bst` | 1.1.1 | netfilter.org, upstream `.sha256sum` |
| `keel/libnfnetlink.bst` | 1.0.2 | netfilter.org, upstream `.sha256sum` |
| `keel/ethtool.bst` | 7.2 | kernel.org, `sha256sums.asc` |

Each element installs its license text under `/usr/share/licenses/keel/<name>/`. `libtirpc`
(for conntrack-tools' RPC header) is `available` in the public cache at the pin; of the new
elements, only the five `keel/*` elements are uncached. With these five elements included,
`bst show` reports 579 elements in the whole graph and `just check-cache` reports 21 uncached
and 558 cached, so a clean machine builds about 27 elements (including the six locally built
Keel overlay elements). Nothing here has been built or run: the image build, `conntrack -L`,
`socat -V`, `ethtool --version` and kubeadm preflight are left to CI.

## Overlay install paths

The overlay elements install what the "Install paths" tables in `docs/hardware.md`,
`docs/network.md` and `docs/userland.md` (PR #24) list. Two kinds of file go through
`/usr/share/factory`:

| Source | Installed at | Copied by |
| --- | --- | --- |
| `files/userland/10-keel-prompt.sh`, `20-keel-editor.sh` | `/usr/share/factory/etc/profile.d/` | `keel-userland.tmpfiles` (`C /etc/profile.d/...`) |
| `files/network/10-keel-sshd.conf` | `/usr/share/factory/etc/ssh/sshd_config.d/10-keel.conf` | `keel-network.tmpfiles` (`C /etc/ssh/sshd_config.d/10-keel.conf`) |

The tmpfiles files are installed as `/usr/lib/tmpfiles.d/keel-userland.conf`,
`keel-network.conf` and `keel-tuned.conf`. A `C` line copies the factory file only when the
`/etc` file is missing, so admin edits survive updates and a factory reset restores the default.
The sshd drop-in goes through `/etc` because freedesktop-sdk's openssh appends
`Include /etc/ssh/sshd_config.d/*.conf` to `sshd_config` and nothing reads
`/usr/lib/ssh/sshd_config.d`. That Include sits at the end of `sshd_config`, so its settings
apply only to keywords the main file leaves unset; check with `sshd -T` on a booted image.

### Time sync

`systemd-timesyncd` is part of freedesktop-sdk's systemd element at the pin: the artifact holds
`usr/lib/systemd/systemd-timesyncd`, `systemd-timesyncd.service`, its sysusers entry and
`/etc/systemd/timesyncd.conf`, and the build does not disable it. The #24 hardware preset
enables it. No element is invented for `chrony`.

### iptables

`components/iptables.bst` builds iptables 1.8.13 and links `iptables`, `ip6tables`, their
`-save`/`-restore` and the `arptables`/`ebtables` names to `xtables-nft-multi`, so the default
commands talk to nf_tables. Upstream builds the legacy tools too and has no switch to turn them
off, so `xtables-legacy-multi`, the explicit `iptables-legacy*` and `ip6tables-legacy*` names
and `iptables-xml` (a link to the legacy binary) are also in the image. Nothing selects them
by default. Checked against the artifact at the pin.

### File capabilities

Rootless Docker and Podman need `newuidmap` and `newgidmap` to hold both `cap_setuid` and
`cap_setgid`. `components/shadow.bst` gives each only one of them. `keel/capabilities.bst`
depends on shadow and has an `initial-script` that runs
`setcap cap_setuid,cap_setgid=ep` on both files. The setuid bit is not used.

How it reaches the image: BuildStream artifacts keep no xattrs. `oci/keel-base.bst` runs
`prepare-image.sh` with `LD_PRELOAD=fakecap.so` and `FAKECAP_DB=/fakecap` and executes every
element's `initial-script` in dependency order. `setcap` writes into fakecap's database and
`build-oci` puts `security.capability` on the file in the OCI layer. This is how shadow and
Dakota's `bluefin/nethogs.bst` do it. `just chunkify`'s `fakecap-restore` step only sets the
`user.component` xattrs that chunkah reads; the capability itself is already in the layer
and chunkah keeps the xattr.

`just check-caps [image]` mounts the exported image and decodes `security.capability` of both
files. It fails unless each is exactly `cap_setuid,cap_setgid=ep` (effective, permitted
`0xc0`, no inheritable bits) and has no setuid or setgid mode bit. Run it after `just export`
and after `just chunkify`.

### First user

`keel/firstboot.bst` installs `/usr/libexec/keel-first-user`, `keel-first-user.service` and
`/usr/lib/systemd/system-preset/10-keel-firstboot.preset` (`enable keel-first-user.service`).
The unit is enabled through the preset, like the other Keel units, and not by a wants symlink.
It carries `ConditionPathExists=/var/lib/keel/first-user/name`, and the script exits 0 when
that file is not readable, so an image without a hand-off directory boots unchanged. The
element depends on the tools the script runs: `useradd` and `chpasswd` (shadow), `getent`
(glibc), `id`, `cut`, `install` and `rm` (Dakota's uutils-coreutils), `bash`, and openssh,
because the unit runs `Before=sshd.service`.

`installer/build.sh --with-firstboot` layers the same two files over the image. It should stop
doing that once this PR merges (this PR does not edit `installer/`). Presets are applied during
the image build by `prepare-image.sh` (`systemctl --root ... preset-all`), so
`/etc/systemd/system/multi-user.target.wants/keel-first-user.service` already exists in the
image. On first boot the unit runs only because `ConditionPathExists=/var/lib/keel/first-user/name`
matches the installer hand-off; without that file the enabled unit is skipped.

## SYSEXT_LEVEL

`SYSEXT_LEVEL` in `/usr/lib/os-release` is the sysext match key (ADR 0005, issue #5). A
`systemd-sysext` extension loads only when its `extension-release` has the same `SYSEXT_LEVEL`
(and a matching `ID`; `ID=keel` is unchanged). The value comes from the variable
`sysext-level` in `include/keel.yml`, currently `'26.08'`, and `elements/keel/os-release.bst`
writes `SYSEXT_LEVEL=%{sysext-level}`.

`26.08` is the freedesktop-sdk branch that Dakota's junction tracks (`track:
freedesktop-sdk-26.08*`). Dakota has no `include/sysext-variables.yml` at the pinned commit, so
there is nothing to copy; `sysext-level` is set by hand and `just check` runs
`just check-sysext-level`, which fails when it differs from the branch in the staged junction.
Other files that need the level (the sysext PR's `include/sysext-variables.yml`) must reuse the
variable `sysext-level`.

Only the stacks, the initramfs and the boot layer re-key when the value changes, because the
os-release element is staged into them. Dakota's other elements keep their cache keys.

## Decisions

- **x86_64-v3 baseline.** Dakota builds x86_64 with `-march=x86-64-v3` (`x86_64_v3: true`), so
  Keel needs Haswell (2013) or newer. Dropping it re-keys every element and loses Dakota's
  caches, so Keel keeps it. aarch64 is deferred to issue #35; only x86_64 is resolved and
  tested here.
- **Kernel and ZFS.** The kernel stays at Dakota's `v7.3.10`. Whether ZFS needs a different
  kernel is decided in #8 (ADR 0006). See "Kernel and ZFS".
- **uutils-coreutils and sudo-rs stay.** They are Dakota's choice and its boot layer expects
  their tools. Revisit only on a concrete failure. The first-boot checks that would show one
  are `keel-first-user`'s `id`, `useradd`, `chpasswd` and `getent`, and the tools that
  `kubeadm` preflight runs.
- **bluefin/common stays.** `ujust` and the `uupd` units need it, and its desktop files are
  inert on a headless image. If that bothers you, propose a headless split of `common` upstream
  rather than overriding the element here.
- **Secure Boot.** Signing of `vmlinuz` and shim is tracked in #32.

## Kernel and ZFS

Keel uses Dakota's kernel: the freedesktop-sdk stable kernel recipe, vendored as
`core/linux-fdsdk.bst` with `CRYPTO_ZSTD=y`. At the current pin that element builds
`v7.3.10` and tracks the 7.3 stable series. The kernel, modules and initramfs come from Dakota's boot
layer unchanged, so Keel builds no kernel of its own and has no module-signing key.
On x86_64, Dakota builds with `-march=x86-64-v3`, which Keel inherits (see "Decisions").

ZFS is open in #8 (ADR 0006 in PR #23). Nothing here implements it. Pinning a ZFS-compatible
LTS kernel would mean replacing `core/linux-fdsdk.bst` through the Dakota junction (an override
changes the cache key of the kernel, the initramfs and everything that depends on them), or
shipping the modules outside the image. That decision belongs in #8.

## Extension points

- `elements/keel/extra.bst`: an empty stack that `keel/deps.bst` depends on. The NVIDIA image
  (#7) and anything else that must be in every image adds elements there. Add a second
  `oci/*.bst` target next to `oci/keel.bst` for a variant that needs its own boot layer.
- Sysexts (#15 to #21) ship outside the image and add nothing to this project.
- `include/keel.yml` holds the image name, owner and URLs, so a variant can change them in one
  place. CI (#4) reads `BST_TARGET`, `BST2_IMAGE` and the `bst_ci_commit` from the Justfile.
- `elements/keel/os-release.bst` writes `SYSEXT_LEVEL` (see "SYSEXT_LEVEL").

## What was and was not validated

Validated in a throwaway tree with the overlay directories checked out from PRs #24, #25 and #26:

- `just check` (`bst show oci/keel.bst` in the pinned bst2 container): the whole graph
  resolves, 573 elements, so every element name above exists at the pin. `check-sysext-level`
  passes, and fails when `sysext-level` is changed.
- `just check-cache`: 15 elements are in no cache and not built locally (Dakota's initramfs and
  boot layer, which the Keel os-release re-keys, and Keel's stacks and `keel/just.bst`). The
  other 558 are in a public cache or were built locally. Six of those are Keel overlay elements
  that were built locally for this check (`keel/firstboot`, `userland`, `network`,
  `hardware`, `os-release`, `capabilities`), so a clean machine builds about 21 elements. The
  counts of earlier revisions are not comparable: this machine's cache already held
  `smartmontools` and `vm/config/resolved.bst`.
- `bst build` of those six elements: they succeed, and the checked-out artifacts hold the
  paths in this page (factory files, tmpfiles files, the first-boot preset, `SYSEXT_LEVEL="26.08"`
  and `ID="keel"` in os-release).
- `keel-first-user` exits 0 when `/var/lib/keel/first-user/name` is absent.
- shellcheck on the Justfile recipe bodies; `just --fmt --check`.

Not validated: `just build`, `just export`, `just chunkify`, `just lint`, `just run-vm`, so
the capability on `newuidmap` and `newgidmap` in the final image (`just check-caps` has not run
against a built image), the preset taking effect, boot, Wi-Fi, firewall or SSH behaviour,
aarch64 graph resolution, and `bootc container lint`. A full build is too large for the
authoring sandbox.

## Third-party notices

The root `NOTICE` file lists them. In short: `project.conf`, the `oci/` elements,
`elements/keel/os-release.bst`, the Justfile and `buildstream-ci.conf` are adapted from
[tuna-os/bst-image-template](https://github.com/tuna-os/bst-image-template) (MIT License),
which in turn adapts [Dakota](https://github.com/projectbluefin/dakota) (projectbluefin/dakota,
MIT License). The Dakota elements in the image are used through the junction, unmodified.
The flow of the Butterknife design is credited without code.
