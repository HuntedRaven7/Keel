# Kubernetes sysexts

Issues #17 (k3s) and #18 (kubeadm, kubelet, kubectl). Parent: #6, epic #14.
Elements: `elements/sysext/keel-k3s.bst`, `elements/sysext/keel-kubeadm.bst`.
Files: `files/k3s/`, `files/kubernetes/`.

## What each sysext contains

| | `keel-k3s` | `keel-kubeadm` |
| --- | --- | --- |
| Element | `elements/sysext/keel-k3s.bst` | `elements/sysext/keel-kubeadm.bst` |
| Extension name (`extension-release.<name>`, image name) | `keel-k3s` | `keel-kubeadm` |
| Release asset (x86_64, level 26.08) | `keel-k3s-26.08-x86_64.raw` | `keel-kubeadm-26.08-x86_64.raw` |
| Version | k3s v1.37.4+k3s1 (`SYSEXT_VERSION_ID=1.37.4`; `verify.sh` allows only decimal components, so the `+k3s1` suffix is dropped) | Kubernetes v1.38.0 |
| Binaries | `/usr/bin/k3s`; `kubectl`, `crictl`, `ctr` are symlinks to it | `/usr/bin/{kubeadm,kubelet,kubectl,crictl}` |
| Container runtime | k3s's embedded containerd (unpacked by k3s into `/var/lib/rancher/k3s`) | containerd 2.4.3 + runc 1.6.1 in `/usr/libexec/keel-kubernetes/containerd/bin/`, unit `keel-containerd.service` |
| CNI | flannel, built into k3s | CNI plugins v1.10.0 in `/usr/libexec/cni/` (no CNI config; install one) |
| Units | `k3s.service`, `k3s-agent.service` | `kubelet.service` + drop-in `10-kubeadm.conf`, `keel-containerd.service` |
| Preset | both disabled | both disabled |
| Modules, sysctls | `overlay`, `br_netfilter`; `bridge-nf-call-iptables/ip6tables` | same |
| Other | NetworkManager "unmanaged" drop-in for CNI interfaces, swap check | same, plus `crictl.yaml`, `kubeadm-config.yaml` sample, tmpfiles |

The extension names follow the ujust recipes (`ujust kubernetes kubeadm`, PR #25), which look for
`keel-<flavor>-<level>-<arch>.raw` and `extension-release.keel-<flavor>`. The `extension` variable in each
element equals the element name, so the descriptor matches the image file name.
Sysctls: `net.ipv4.ip_forward` is set by the base image only (`90-keel-sysctl.conf`). These sysexts set
only the two `bridge-nf-call` keys and load the modules. `net.ipv6.conf.all.forwarding` is not set.

Everything is a pinned official release. Each source in the element carries the sha256 that the
upstream publishes: the k3s `sha256sum-<arch>.txt`, the `.sha256` files on `dl.k8s.io` (source alias `k8s_release` in `include/keel.yml`), the containerd
`.sha256sum` files, `runc.sha256sum`, and the CNI and cri-tools `.sha256` files. No `curl | sh`
installer is used. Both elements build from `x86_64` and `aarch64` sources.

Install paths are under `/usr` only (a sysext cannot ship `/etc` or `/var`). Files that must live in
`/etc` are copied by tmpfiles from `/usr/share/factory/etc/`. Nothing in the sysexts starts when merged.

Bump all versions of one element together, by hand: there is no renovate rule for these URLs yet.

## Release metadata (shared include)

Both elements use `(@): include/sysext-release.yml` and `include/sysext-variables.yml` from
`feat/sysext-core`. The include writes `/usr/lib/extension-release.d/extension-release.<extension>` with
`ID=keel`, `SYSEXT_LEVEL`, `SYSEXT_ID`, `SYSEXT_VERSION_ID`, `ARCHITECTURE` and `EXTENSION_RELOAD_MANAGER=1`.
`sysext-level` is the project variable in `include/keel.yml` (also written to the host `os-release`).
Nothing needs to be patched or copied to build these elements.

## Which container runtime for kubeadm

kubeadm needs a CRI. Choices:

| | A. containerd from the Docker sysext | B. separate containerd in the `keel-kubeadm` sysext (chosen) |
| --- | --- | --- |
| Needs Docker sysext | yes, always | no |
| Binaries | Docker's `/usr/bin/containerd`, `runc` | own copies, private directory |
| Socket | `/run/containerd/containerd.sock`, shared with dockerd | `/run/keel-containerd/containerd.sock` |
| Image store | shared with Docker (`k8s.io` namespace is separate from `moby`) | `/var/lib/keel-containerd`, own |
| Version control | tied to Docker releases and to the CRI version the kubelet needs | pinned with the Kubernetes release |
| Cost | none | about 90 MB of extra binaries (containerd, runc, ctr) before compression; kubeadm needs `--cri-socket` |
| Upgrade risk | a Docker update restarts the runtime under the kubelet | independent |

Decision: B. A sysext must not depend silently on another one. With A, `ujust kubernetes kubeadm`
would break when the Docker sysext is absent or at another `SYSEXT_LEVEL`. With B, the two sysexts
share no file and no socket. The price is that kubeadm does not find the socket on its own:

- `kubeadm init --config /usr/share/keel-kubernetes/kubeadm-config.yaml` sets `criSocket`, `cgroupDriver: systemd` and `failSwapOn: true`. Copy and edit it first.
- Without a config file, pass `--cri-socket unix:///run/keel-containerd/containerd.sock` to `init` and `join`.
- `/etc/crictl.yaml` is created by tmpfiles and points `crictl` at the same socket.
- The containerd config is `/usr/lib/keel-kubernetes/containerd.toml` (SystemdCgroup on, CNI binaries in `/usr/libexec/cni`, NRI off, sockets and state moved). To change it, add a drop-in `/etc/systemd/system/keel-containerd.service.d/` that points `--config` at your own copy.

Finding while writing the config (checked with containerd 2.4.3): in config version 4 the `[grpc]` and
`[ttrpc]` tables are ignored. The socket must be set under `[plugins.'io.containerd.server.v1.grpc']`
and `...ttrpc'`. NRI also defaults to `/var/run/nri/nri.sock`, which Docker's containerd would use too, so it is disabled.

`ctr` is installed in the private directory only (`/usr/libexec/keel-kubernetes/containerd/bin/ctr`),
so it does not shadow Docker's `/usr/bin/ctr`. Use `ctr -a /run/keel-containerd/containerd.sock -n k8s.io`.

Start order. `ujust kubernetes kubeadm` runs `systemctl enable --now keel-containerd.service` right after
the merge, so the CRI socket exists before `kubeadm init`. It only enables `kubelet.service`, without
starting it (the kubelet would restart every 10 seconds until `kubeadm init`). `kubelet.service` also has
`Wants=keel-containerd.service`. No manual `systemctl enable --now` step is needed.
`ujust kubernetes-remove` stops and disables both units before it removes the image.

## Swap must be off

- Keel ships no swap and no zram. PR #24 adds `files/hardware/zram-generator.conf` with no `[zramN]`
  section (an empty override), and the image stack lists no zram-generator package
  (`elements/oci/layers/keel-stack.bst`). Verified by reading both; not verified on a booted image.
- `kubelet.service` runs `ExecStartPre=/usr/libexec/keel-kubernetes/swap-check fail`. If `/proc/swaps`
  lists an area, the kubelet does not start and the journal says why. systemd has no `ConditionSwap`,
  so a script does it. `kubelet` itself also refuses to run with swap while `failSwapOn: true`.
- `k3s.service` and `k3s-agent.service` run `swap-check warn`: a warning in the journal, then k3s starts.
  Whether k3s itself refuses swap is not verified here (assumed: k3s runs its kubelet with
  `fail-swap-on=false`).
- To run with swap on purpose: set `failSwapOn: false` in the kubelet config (and enable the
  `NodeSwap` feature gate with `memorySwap.swapBehavior` if you want pods to use it), and put
  `KEEL_ALLOW_SWAP=1` in `/etc/default/kubelet`.
- `vm.swappiness = 10` from the base image only matters if an admin adds swap anyway.

## Other kubeadm details

- The control plane mounts `/usr/libexec/kubernetes/kubelet-plugins/volume/exec`. `/usr` is read-only,
  so the sysext ships that empty directory. Not verified on a running cluster.
- `kubelet.service` is the upstream unit with `/usr/bin` paths. The drop-in `10-kubeadm.conf` is the
  upstream one: it reads `/var/lib/kubelet/kubeadm-flags.env` (written by `kubeadm`) and `/etc/default/kubelet`.
  The base files were written from memory of the `kubernetes/release` templates, not diffed against them.
- `kubeadm config validate` accepts the sample config (v1beta4) with the pinned kubeadm 1.38.0.
- kubeadm preflight looks for host tools (`ip`, `iptables`, `mount`, `nsenter`, `ethtool`, `socat`, `conntrack`, depending on version).
  The base image now has `iptables` (nft-backed). `socat`, `conntrack-tools` and `ethtool` have no elements
  yet (issue #38, `docs/base-image.md`). Until they land, `kubeadm init` preflight will warn or fail on
  them (`--ignore-preflight-errors` is a workaround you must choose yourself). The other tools were not
  checked on a built image. Run `kubeadm init phase preflight` on a built image.
- The CNI `portmap` and `firewall` plugins call `iptables`. If you use them, `iptables` must exist on the host; the base image provides it.
- Kubernetes v1.38.0 is the version on `dl.k8s.io/release/stable.txt` and k3s v1.37.4 is the latest k3s
  release, both read on 2026-12-22. They are one minor version apart, so a cluster that mixes k3s and kubeadm nodes is out of scope (it is not supported, see below).

## Coexistence matrix

Legend: **V** verified (checked in this PR, by reading files or building), **A** assumed from upstream
behavior or documentation and not tested on a running Keel host, **?** not known.
Nothing below was tested on a running Keel system. Merge, start, and run tests belong to the sysext CI (#21).

| Topic | k3s | kubeadm (kubelet) | Docker sysext | Podman (in image) |
| --- | --- | --- | --- | --- |
| API server port | 6443/tcp (A) | 6443/tcp (A) | none | none |
| Kubelet port | 10250/tcp (A) | 10250/tcp (A) | none | none |
| Other listening ports | 8472/udp flannel VXLAN, 2379-2380 embedded etcd (HA), 51820/udp WireGuard backend, 5001 registry mirror (A, upstream docs, not re-read) | 2379-2380 etcd, 10257, 10259, NodePorts 30000-32767 (A) | none by default | none |
| Runtime socket | `/run/k3s/containerd/containerd.sock` (A) | `/run/keel-containerd/containerd.sock` (V, in `containerd.toml`; socket creation tested only up to listener setup in a user namespace) | `/run/docker.sock`, `/run/containerd/containerd.sock` (from Dakota) | `/run/podman/podman.sock`, only when its socket unit is on |
| Runtime state | `/var/lib/rancher/k3s` | `/var/lib/keel-containerd`, `/var/lib/kubelet` | `/var/lib/docker`, `/var/lib/containerd` | `/var/lib/containers` |
| CNI config | k3s-private dir under `/var/lib/rancher/k3s/agent/etc/cni/net.d` (A) | `/etc/cni/net.d` (V) | none (own `docker0`) | netavark, `/etc/containers/networks` (A) |
| Pod/default subnets | pods 10.42.0.0/16, services 10.43.0.0/16 (A) | chosen by you, sample 10.244.0.0/16 (V) | 172.17.0.0/16 (A) | 10.88.0.0/16 (A) |
| Firewall backend | embedded iptables, nft variant (A) | kube-proxy in a container (iptables or nftables mode, A) | `--firewall-backend=nftables` in Dakota's unit (from issue #6) | netavark with nftables (A) |
| cgroup driver | k3s picks (A) | systemd, set in sample config and containerd.toml (V) | dockerd on a cgroup v2 systemd host uses systemd (A) | systemd (A) |
| Needs swap off | warns (V, our check) | refuses (V) | no | no |

### Pairs

| Pair | Verdict | Why |
| --- | --- | --- |
| k3s with kubeadm | **Not supported.** `ujust kubernetes` refuses the second one. | Both provide `/usr/bin/kubectl` and `crictl`, both want 6443 and 10250, both own the node's CNI and kube-proxy rules. Would also need two kubelets. |
| kubeadm with Docker sysext | **Should work, untested.** | Separate containerd, separate sockets and state by design (V on paths). Shared: the kernel's netfilter. Docker sets forward policy rules (assumed) that can drop pod traffic between nodes; check with `nft list ruleset`. Docker sets `ip_forward` itself and the base image sets it too; this sysext sets none, so no conflict. Both ship `overlay`/`br_netfilter`. |
| k3s with Docker sysext | **Should work, untested.** | k3s uses its own containerd and socket (A), so no socket clash. Same shared-netfilter caveat. Do not use `k3s --docker`. |
| kubeadm or k3s with Podman | **Should work, untested.** | Podman has no daemon by default and uses netavark, not CNI config (A). Subnets differ (see table). Keep Podman's 10.88.0.0/16 out of your pod CIDR. |
| k3s or kubeadm with Keel's firewall | **Needs action.** | `inet keel` drops input by default (`docs/network.md` in PR #24). Open what you use with `ujust open-port`: 6443/tcp for a remote API, 10250/tcp and 8472/udp between nodes. Whether traffic from pods to the host (for example to the API server at its node IP) is accepted is unverified; the forward chain accepts everything, the input chain may not for CNI interfaces. |
| Either with NetworkManager | **Mitigated, untested.** | Each sysext ships `NetworkManager/conf.d` with `unmanaged-devices` for `cni*`, `flannel*`, `cali*`, `veth*` and similar, as the k3s docs advise. |
| iptables vs nftables mixing | **?** | The base image ships `nftables` and an nft-backed `iptables`. k3s embeds its own iptables; kube-proxy in kubeadm brings its own. Whether the legacy and nft variants end up mixed on one host is not known. |

## Disclaimer text used by the ujust recipes

From `files/just/lib/keel-common.sh` on `feat/ujust-recipes` (PR #25). Keep this page and that file in step.
`<name>` is `keel-k3s` or `keel-kubeadm`.

```
DISCLAIMER: the Docker sysext is installed. <name> coexistence with Docker (containerd sockets, nftables/iptables rules, cgroup driver) is UNTESTED.
```

and, when installing Docker with a Kubernetes sysext present:

```
DISCLAIMER: a Kubernetes sysext is installed. Coexistence with Docker is UNTESTED.
```

Other messages that apply here: `swap is active; kubelet and k3s expect swap to be off.`;
`<other> is installed; k3s and kubeadm do not coexist. Run the kubernetes-remove recipe for <other> first.`;
`kubelet is enabled but idle until you run 'kubeadm init' or 'kubeadm join'.`;
`cluster state (/var/lib/rancher, /etc/kubernetes, /var/lib/kubelet) was left in place.`

## Not done, open questions

- `ujust kubernetes-remove` stops and disables `keel-containerd.service` but leaves `/var/lib/keel-containerd` in place.
- Missing preflight tools `socat`, `conntrack-tools`, `ethtool` (issue #38): see "Other kubeadm details".
- Signing of the images comes later (ADR 0008, issue #33). The images are unsigned for now.
- k3s uninstall and `k3s-killall.sh` are not shipped. `systemctl stop k3s` leaves pods running (`KillMode=process`, as upstream); `k3s-killall.sh` from the upstream repo is not included.
- No SELinux policy for k3s (not needed on Keel at this point).
