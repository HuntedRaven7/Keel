# kubeadm sysext (issue #18): kubeadm, kubelet, kubectl, crictl, a private
# containerd + runc and the CNI plugins, all from pinned official releases.
# The sysext is named "kubeadm": ujust and the release asset names use that name
# (docs/ujust.md in PR #25). The extension-release file is therefore
# extension-release.kubeadm.
#
# The CRI is this sysext's own containerd (keel-containerd.service, socket
# /run/keel-containerd/containerd.sock), not the Docker sysext's. See
# docs/sysexts-kubernetes.md for the reasoning.
#
# The release metadata include is Dakota's (include/sysext-release.yml at
# projectbluefin/dakota b7ff4924). It comes from the shared sysext work on
# feat/sysext-core; see docs/sysexts-kubernetes.md.
#
# Versions, bumped together by hand (no renovate rule yet):
#   Kubernetes v1.38.0, containerd 2.4.3, runc 1.6.1, CNI plugins v1.10.0, cri-tools v1.38.0
kind: manual
(@): include/sysext-release.yml

sources:
  # Kubernetes binaries from dl.k8s.io; ref is the content of the matching .sha256 file.
  - kind: remote
    filename: kubeadm
    (?):
      - arch == "x86_64":
          url: https://dl.k8s.io/release/v1.38.0/bin/linux/amd64/kubeadm
          ref: a2d3d94a17bd3006efc729e37c48489fdadb25d2f52d4e942e4fa251fb487b12
      - arch == "aarch64":
          url: https://dl.k8s.io/release/v1.38.0/bin/linux/arm64/kubeadm
          ref: e556f49fbdc74d06f816f74d661497ebc06e35595f20e2ea9d488cffd32e096d
  - kind: remote
    filename: kubelet
    (?):
      - arch == "x86_64":
          url: https://dl.k8s.io/release/v1.38.0/bin/linux/amd64/kubelet
          ref: 5d0162dbabbb0bb933e77032e488ed1f96b7276f9d52d5e1d0d6034d31ab5c44
      - arch == "aarch64":
          url: https://dl.k8s.io/release/v1.38.0/bin/linux/arm64/kubelet
          ref: 14397fa5aa1eacb6575a890dedad0c55ec3d6da0906f78d058f0916071a32608
  - kind: remote
    filename: kubectl
    (?):
      - arch == "x86_64":
          url: https://dl.k8s.io/release/v1.38.0/bin/linux/amd64/kubectl
          ref: 1926169e7cc6b4db41157ea544fb523ef2bf610602d2685839e5628fea9c6cdd
      - arch == "aarch64":
          url: https://dl.k8s.io/release/v1.38.0/bin/linux/arm64/kubectl
          ref: 221b7e17e75568a6b65f8c73e8c2db5392784c0083328b83e9c80e603817eee0
  # crictl: tarball with one file, "crictl".
  - kind: tar
    directory: crictl
    base-dir: ''
    (?):
      - arch == "x86_64":
          url: github_files:kubernetes-sigs/cri-tools/releases/download/v1.38.0/crictl-v1.38.0-linux-amd64.tar.gz
          ref: 0c88573bc61e6af0093ccd65297532d22955456a4cdd953454e32eb0c6be40a9
      - arch == "aarch64":
          url: github_files:kubernetes-sigs/cri-tools/releases/download/v1.38.0/crictl-v1.38.0-linux-arm64.tar.gz
          ref: 7466d61c9963da916b51a737e359eec68fc5f02a496bda9114cf39a2ab7b2a30
  # containerd: tarball with bin/{containerd,containerd-shim-runc-v2,ctr,containerd-stress}.
  - kind: tar
    directory: containerd
    base-dir: ''
    (?):
      - arch == "x86_64":
          url: github_files:containerd/containerd/releases/download/v2.4.3/containerd-2.4.3-linux-amd64.tar.gz
          ref: 6dd3ba14eaf09019fc38e75a37943f1465d042044587919e3423214775c46f3c
      - arch == "aarch64":
          url: github_files:containerd/containerd/releases/download/v2.4.3/containerd-2.4.3-linux-arm64.tar.gz
          ref: 31c76b73c798aab4917ffd8664df0b97e9f378ad217b1edde81cc3bff1bcf19b
  - kind: remote
    filename: runc
    (?):
      - arch == "x86_64":
          url: github_files:opencontainers/runc/releases/download/v1.6.1/runc.amd64
          ref: 6365b6142b042ad76e8bee7e9d2e55713f6ff67e7a764590257fc70b1a63fac8
      - arch == "aarch64":
          url: github_files:opencontainers/runc/releases/download/v1.6.1/runc.arm64
          ref: ee5749fa3e7478e8579c4c74db8d83f1a3636ce89f9527a83b573b468ab6eca5
  # CNI reference plugins (bridge, host-local, loopback, portmap, ...).
  - kind: tar
    directory: cni
    base-dir: ''
    (?):
      - arch == "x86_64":
          url: github_files:containernetworking/plugins/releases/download/v1.10.0/cni-plugins-linux-amd64-v1.10.0.tgz
          ref: ce8603d6a1bd448efba5bd6dc44f38dce349f821aa57e1bb354b52628ebf1853
      - arch == "aarch64":
          url: github_files:containernetworking/plugins/releases/download/v1.10.0/cni-plugins-linux-arm64-v1.10.0.tgz
          ref: 4f25d7f136be368746185fba6557d799cf3e1890f7556d450744ea20d300d68c
  - kind: local
    path: files/kubernetes
    directory: files

variables:
  extension: kubeadm
  # Kubernetes version without the "v". Keep in step with the URLs above.
  extension-version: '1.38.0'
  extension-reload-manager: '1'

config:
  install-commands:
    (>):
      - |
        for bin in kubeadm kubelet kubectl; do
          install -Dm755 "${bin}" "%{install-root}%{bindir}/${bin}"
        done
        install -Dm755 crictl/crictl "%{install-root}%{bindir}/crictl"

        # Private containerd directory: nothing here shadows Docker's /usr/bin/containerd, runc or ctr.
        priv="%{install-root}%{libexecdir}/keel-kubernetes/containerd/bin"
        install -Dm755 -t "${priv}" containerd/bin/containerd containerd/bin/containerd-shim-runc-v2 containerd/bin/ctr
        install -Dm755 runc "${priv}/runc"

        # CNI plugins: every executable file in the tarball.
        install -d "%{install-root}%{libexecdir}/cni"
        for p in cni/*; do
          [ -f "${p}" ] && [ -x "${p}" ] && install -m755 "${p}" "%{install-root}%{libexecdir}/cni/"
        done
        install -Dm644 cni/LICENSE "%{install-root}%{datadir}/licenses/keel/kubernetes/LICENSE.cni-plugins"

        # The kubeadm control plane mounts this host path. /usr is read-only, so it must already exist.
        install -d "%{install-root}%{libexecdir}/kubernetes/kubelet-plugins/volume/exec"

        install -Dm755 files/keel-swap-check "%{install-root}%{libexecdir}/keel-kubernetes/swap-check"
        install -Dm644 files/kubelet.service files/keel-containerd.service -t "%{install-root}%{indep-libdir}/systemd/system"
        install -Dm644 files/10-kubeadm.conf "%{install-root}%{indep-libdir}/systemd/system/kubelet.service.d/10-kubeadm.conf"
        install -Dm644 files/80-keel-kubernetes.preset "%{install-root}%{indep-libdir}/systemd/system-preset/80-keel-kubernetes.preset"
        install -Dm644 files/keel-kubernetes-modules.conf "%{install-root}%{indep-libdir}/modules-load.d/keel-kubernetes.conf"
        install -Dm644 files/61-keel-kubernetes.sysctl.conf "%{install-root}%{indep-libdir}/sysctl.d/61-keel-kubernetes.conf"
        install -Dm644 files/keel-kubernetes.tmpfiles "%{install-root}%{indep-libdir}/tmpfiles.d/keel-kubernetes.conf"
        install -Dm644 files/keel-networkmanager.conf "%{install-root}%{indep-libdir}/NetworkManager/conf.d/keel-kubernetes.conf"
        install -Dm644 files/containerd.toml "%{install-root}%{indep-libdir}/keel-kubernetes/containerd.toml"
        install -Dm644 files/crictl.yaml "%{install-root}%{datadir}/factory/etc/crictl.yaml"
        install -Dm644 files/kubeadm-config.yaml "%{install-root}%{datadir}/keel-kubernetes/kubeadm-config.yaml"
        printf 'Apache-2.0: Kubernetes, containerd, runc, cri-tools, CNI plugins\n' >"%{install-root}%{datadir}/licenses/keel/kubernetes/LICENSE"
