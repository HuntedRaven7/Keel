# Networking, firewall and SSH

Issue: #9. Files live in `files/network/`. Plain overlays; each file's first
line gives its install path.

| File | Install path | Purpose | Source / reference |
|---|---|---|---|
| `10-keel-nm.conf` | `/usr/lib/NetworkManager/conf.d/10-keel.conf` | `dns=systemd-resolved`, `rc-manager=unmanaged`, per-connection mDNS on. DHCP, Wi-Fi and WWAN are NetworkManager defaults. | `NetworkManager.conf(5)` |
| `10-keel-resolved.conf` | `/usr/lib/systemd/resolved.conf.d/10-keel.conf` | `MulticastDNS=yes`, `LLMNR=no`. | `resolved.conf(5)` |
| `keel-network.tmpfiles` | `/usr/lib/tmpfiles.d/keel-network.conf` | `/etc/resolv.conf` -> resolved stub; creates `/etc/nftables.d` and `/etc/ssh/sshd_config.d`. | `tmpfiles.d(5)` |
| `keel.nft` | `/usr/lib/keel/nftables.nft` | Table `inet keel`: input policy drop; allows loopback, established/related, ICMP/ICMPv6, SSH 22, mDNS 5353, DHCPv6 client. Sets `extra_tcp_ports` and `extra_udp_ports`; ends with `include "/etc/nftables.d/*.nft"`. | nftables wiki |
| `keel-nftables.service` | `/usr/lib/systemd/system/` | Loads the ruleset at boot. Own unit instead of `nftables.service`, which reads `/etc/sysconfig/nftables.conf`. | Keel-specific |
| `10-keel-network.preset` | `/usr/lib/systemd/system-preset/` | Enables NetworkManager, resolved, firewall, sshd; disables networkd. | uCore `10-ucore.preset` |
| `10-keel-sshd.conf` | `/usr/lib/ssh/sshd_config.d/10-keel.conf` | Password login allowed, `PermitRootLogin prohibit-password`. | Ubuntu defaults; drop-in style from uCore `90-enable-localhost-passwords.conf` |
| `packages.txt` | n/a | Package list (names TBD for freedesktop-sdk). | issue #9 |

## Opening a port (for the future `ujust open-port`)

Write `/etc/nftables.d/<name>.nft`:

```
add element inet keel extra_tcp_ports { 8080 }
```

then `systemctl reload keel-nftables`.

## Caveats

- Forward and output chains accept everything so podman and Kubernetes keep
  working. Tighten later if wanted.
- The sshd drop-in is in `/usr/lib/ssh/sshd_config.d/`. This only takes effect
  if the base `sshd_config` includes that directory. Not verified against
  Dakota; fallback is `/usr/share/factory/etc/ssh/sshd_config.d/`.
- Bluetooth and Cockpit are excluded.
