# Server packages. The Fedora-style names in files/*/packages.txt (PR #24) map
# to elements here; docs/base-image.md has the table and the MISSING list.
kind: stack

depends:
  # ── Network (files/network/packages.txt, #9) ────────────────────────────
  # NetworkManager with nmcli. Wi-Fi works through wpa_supplicant, WWAN
  # through ModemManager (both are runtime dependencies of this element).
  # nmtui is NOT built: gnome-build-meta passes -Dnmtui=false (MISSING).
  - gnome-build-meta.bst:core-deps/NetworkManager.bst
  - freedesktop-sdk.bst:components/wpa-supplicant.bst
  - gnome-build-meta.bst:gnomeos-deps/wpa-supplicant-config.bst
  - freedesktop-sdk.bst:components/modemmanager.bst
  - dakota.bst:bluefin/networkmanager-polkit.bst
  - dakota.bst:bluefin/network.bst
  # systemd-resolved is part of systemd; this adds the resolved.conf and preset.
  - freedesktop-sdk.bst:vm/config/resolved.bst
  - freedesktop-sdk.bst:components/nftables.bst
  # iptables, nft-backed: iptables, ip6tables, their -save/-restore and
  # arptables/ebtables are links to xtables-nft-multi. The element also
  # installs xtables-legacy-multi and the explicit *-legacy names (upstream
  # builds both and has no switch); nothing selects them by default.
  # Docker calls `iptables`.
  - freedesktop-sdk.bst:components/iptables.bst
  # Needed by kubeadm preflight, the CNI portmap/firewall plugins and
  # kube-proxy (#38). Keel's own elements; no cached element exists.
  - keel/ethtool.bst
  - keel/socat.bst
  - keel/conntrack-tools.bst
  # openssh client and server, with sshd.service and its sysusers entry.
  - freedesktop-sdk.bst:components/openssh-systemd.bst

  # ── Hardware (files/hardware/packages.txt, #8) ──────────────────────────
  - gnome-build-meta.bst:core-deps/fwupd.bst
  - gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/smartmontools.bst
  - dakota.bst:bluefin/lm-sensors.bst
  - freedesktop-sdk.bst:components/pciutils.bst
  - freedesktop-sdk.bst:components/usbutils.bst
  - gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/nvme-cli.bst
  - freedesktop-sdk.bst:components/mdadm.bst
  - freedesktop-sdk.bst:components/dmidecode.bst

  # ── Userland (files/userland/packages.txt, #12) ─────────────────────────
  - freedesktop-sdk.bst:components/git.bst
  - freedesktop-sdk.bst:components/curl.bst
  # wget2 installs a `wget` symlink.
  - freedesktop-sdk.bst:components/wget2.bst
  - freedesktop-sdk.bst:components/vim.bst
  - freedesktop-sdk.bst:components/nano.bst
  - gnome-build-meta.bst:gnomeos-deps/nano-default-editor.bst
  - freedesktop-sdk.bst:components/jq.bst
  - freedesktop-sdk.bst:components/rsync.bst
  - freedesktop-sdk.bst:components/zip.bst
  - freedesktop-sdk.bst:components/tar.bst
  - freedesktop-sdk.bst:components/gzip.bst
  - freedesktop-sdk.bst:components/xz.bst
  - freedesktop-sdk.bst:components/less.bst
  - freedesktop-sdk.bst:components/strace.bst
  - freedesktop-sdk.bst:components/iputils.bst
  - freedesktop-sdk.bst:components/procps.bst
  - freedesktop-sdk.bst:components/man-db.bst
  - freedesktop-sdk.bst:components/which.bst
  - freedesktop-sdk.bst:components/file.bst

  # ── Containers (#12): Podman, no Distrobox ──────────────────────────────
  - freedesktop-sdk.bst:components/podman.bst
  - freedesktop-sdk.bst:components/containers-common.bst
  - freedesktop-sdk.bst:components/skopeo.bst

  # ── Updates and commands ────────────────────────────────────────────────
  # uupd. Its units, timer and /etc/uupd/config.json come from
  # bluefin/common.bst, which this element depends on. common also ships
  # `ujust` and the just entry point that files/just extends.
  - dakota.bst:bluefin/uupd.bst
  - gnome-build-meta.bst:freedesktop-sdk-extra.bst:components/just.bst
