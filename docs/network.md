# Networking, firewall and SSH

Issue: #9. Files live in `files/network/`. Plain overlays; each file's first
line gives its install path.

| File | Install path | Purpose | Source / reference |
|---|---|---|---|
| `10-keel-nm.conf` | `/usr/lib/NetworkManager/conf.d/10-keel.conf` | `dns=systemd-resolved`, `rc-manager=unmanaged`, per-connection mDNS on. DHCP, Wi-Fi and WWAN are NetworkManager defaults. | `NetworkManager.conf(5)` |
| `10-keel-resolved.conf` | `/usr/lib/systemd/resolved.conf.d/10-keel.conf` | `MulticastDNS=yes`, `LLMNR=no`. | `resolved.conf(5)` |
| `keel-network.tmpfiles` | `/usr/lib/tmpfiles.d/keel-network.conf` | `/etc/resolv.conf` -> resolved stub; creates `/etc/nftables.d` and `/etc/ssh/sshd_config.d`; copies the sshd drop-in from the factory dir into `/etc/ssh/sshd_config.d/` when absent. | `tmpfiles.d(5)` |
| `keel.nft` | `/usr/lib/keel/nftables.nft` | Table `inet keel`: input policy drop; allows loopback, established/related, ICMP/ICMPv6, SSH 22, mDNS 5353, DHCPv6 client. Sets `extra_tcp_ports` and `extra_udp_ports`; ends with `include "/etc/nftables.d/*.nft"`. | nftables wiki |
| `keel-nftables.service` | `/usr/lib/systemd/system/` | Loads the ruleset at boot. Own unit instead of `nftables.service`, which reads `/etc/sysconfig/nftables.conf`. | Keel-specific |
| `10-keel-network.preset` | `/usr/lib/systemd/system-preset/` | Enables NetworkManager, resolved, firewall, sshd; disables networkd. | uCore `10-ucore.preset` |
| `10-keel-sshd.conf` | `/usr/share/factory/etc/ssh/sshd_config.d/10-keel.conf`, copied to `/etc/ssh/sshd_config.d/10-keel.conf` | Password login allowed, `PermitRootLogin prohibit-password`. | Ubuntu defaults; drop-in style from uCore `90-enable-localhost-passwords.conf` |
| `packages.txt` | n/a | Package list (names TBD for freedesktop-sdk). | issue #9 |

## Opening a port (for the future `ujust open-port`)

Write `/etc/nftables.d/<name>.nft`:

```
add element inet keel extra_tcp_ports { 8080 }
```

then `systemctl reload keel-nftables`.

## Caveats

- Forward and output chains accept everything so podman and Kubernetes keep
  working. Users who want egress limits can add their own nftables table.
- Docker published ports are DNAT'ed and pass through forward (accept), so they
  never hit the input chain. This is expected. `-p 127.0.0.1:8080:80`
  restricts a port to localhost. Traffic from a container to a host-bound
  service still hits input.
- freedesktop-sdk's openssh only reads `/etc/ssh/sshd_config.d`, so the drop-in
  is shipped under `/usr/share/factory/etc/` and copied by tmpfiles `C`.
  Verify the effective settings with `sshd -T` on a booted image (not done yet).
- Bluetooth and Cockpit are excluded.

## Install paths

Final install paths, for the base image PR. Mode is 0644 unless noted.

| Source (`files/network/`) | Final install path |
|---|---|
| `10-keel-nm.conf` | `/usr/lib/NetworkManager/conf.d/10-keel.conf` |
| `10-keel-resolved.conf` | `/usr/lib/systemd/resolved.conf.d/10-keel.conf` |
| `keel-network.tmpfiles` | `/usr/lib/tmpfiles.d/keel-network.conf` |
| `keel.nft` | `/usr/lib/keel/nftables.nft` |
| `keel-nftables.service` | `/usr/lib/systemd/system/keel-nftables.service` |
| `10-keel-network.preset` | `/usr/lib/systemd/system-preset/10-keel-network.preset` |
| `10-keel-sshd.conf` | `/usr/share/factory/etc/ssh/sshd_config.d/10-keel.conf` |
| `packages.txt` | not installed |
