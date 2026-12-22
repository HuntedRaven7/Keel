# Hardware enablement

Issue: #8. Files live in `files/hardware/`. They are plain overlays; the
BuildStream elements that install them do not exist yet. Each file starts with
an `Install:` comment giving its target path in the image.

| File | Install path | Purpose | Source / reference |
|---|---|---|---|
| `10-keel-lid.conf` | `/usr/lib/systemd/logind.conf.d/10-keel-lid.conf` | Ignore lid (battery, external power, docked), idle and suspend/hibernate keys so a laptop runs as a server. No blanking logic is shipped, so the console login prompt stays visible. | `logind.conf(5)`; Keel-specific |
| `masks/*.target` | `/usr/lib/systemd/system/` | Symlinks to `/dev/null` masking `sleep`, `suspend`, `hibernate`, `hybrid-sleep`. Vendor-dir masks work like `systemctl mask` without writing `/etc`. | `systemd.unit(5)` |
| `10-keel-hardware.preset` | `/usr/lib/systemd/system-preset/` | Enables tuned, irqbalance, thermald, chronyd, smartd, fwupd and the notify timer. | uCore `10-ucore.preset`; Dakota `files/incus/80-incus.preset` |
| `keel-tuned.tmpfiles` | `/usr/lib/tmpfiles.d/keel-tuned.conf` | Seeds `/etc/tuned/active_profile` with `throughput-performance` only when absent, so `tuned-adm profile` choices persist. | tuned docs. uCore disables tuned; Keel differs by request |
| `keel-fwupd-notify{,.service,.timer}` | `/usr/libexec/` (0755), `/usr/lib/systemd/system/` | Daily `fwupdmgr get-updates`; result goes to the journal (tag `keel-fwupd-notify`) and `/run/motd.d/50-keel-firmware`. It never applies updates. | Keel-specific |
| `zram-generator.conf` | `/usr/lib/systemd/zram-generator.conf` | Empty config: no zram device. Kubernetes' kubelet refuses to run with swap on by default, and swap hides memory pressure. | uCore ships an active `[zram0]` (`etc/systemd/zram-generator.conf`); Keel overrides |
| `90-keel-sysctl.conf` | `/usr/lib/sysctl.d/90-keel.conf` | BBR + fq, low swappiness, inotify and file limits, forwarding, loose rp_filter for containers. | uCore `etc/sysctl.conf` (qdisc, BBR); rest standard Kubernetes host values |
| `keel-modules.conf` | `/usr/lib/modules-load.d/keel.conf` | Loads `overlay`, `br_netfilter`, `tcp_bbr`. | Dakota `files/incus/incus-modules.conf` (format) |
| `packages.txt` | n/a | Package list, Fedora-style names. Mapping to freedesktop-sdk names is TBD (see `# note:` lines). | issue #8 |

Wi-Fi is supported (see `docs/network.md`). Bluetooth, Cockpit and desktop
components are excluded.

## Reviewed, not adopted

`projectbluefin/common` `system_files` is mostly desktop content (dconf, flatpak,
bazaar, wallpaper). Nothing was copied. `profile.d/` and the brew preinstall
units were noted for #12.

## Open decisions

- **ZFS** is not implemented. The kernel strategy (pin an older LTS kernel in
  BuildStream or vendor an Ubuntu kernel; sysext or in-image) is tracked in #8.
- Whether the `sysctl` forwarding values should instead be set by the
  Kubernetes sysext.
- Mapping `microcode` and `linux-firmware` to Dakota's kernel/firmware elements.
