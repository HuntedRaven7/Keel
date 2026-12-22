# k3s sysext (issue #17): the official static k3s binary plus kubectl, crictl
# and ctr as symlinks to it (k3s dispatches on argv[0]). No install script is used.
# The sysext is named "keel-k3s": the image is keel-k3s-<level>-<arch>.raw and
# the descriptor is extension-release.keel-k3s (`ujust kubernetes k3s`).
# Release metadata comes from include/sysext-release.yml.
kind: manual
(@): include/sysext-release.yml

sources:
  - kind: remote
    filename: k3s
    (?):
      - arch == "x86_64":
          url: github_files:k3s-io/k3s/releases/download/v1.37.4+k3s1/k3s
          ref: ad6b0a993104a25431e33689048daa021c446e0dbe084da22ab3efe4cea65107
      - arch == "aarch64":
          url: github_files:k3s-io/k3s/releases/download/v1.37.4+k3s1/k3s-arm64
          ref: 01b36617b995c4f796072a711c52eb82631cb7340e0de07884b80ff6125118f0
  - kind: local
    path: files/k3s
    directory: files
  - kind: local
    path: files/kubernetes/keel-swap-check
    directory: files

variables:
  extension: keel-k3s
  # Upstream tag v1.37.4+k3s1 without the "v" and the "+k3s1" build suffix:
  # scripts/sysext/verify.sh accepts only decimal components in SYSEXT_VERSION_ID.
  # Keep in step with the URLs above.
  extension-version: '1.37.4'
  # Units are added: PID 1 must rediscover them after a merge.
  extension-reload-manager: '1'

config:
  install-commands:
    (>):
      - |
        install -Dm755 k3s "%{install-root}%{bindir}/k3s"
        for tool in kubectl crictl ctr; do
          ln -s k3s "%{install-root}%{bindir}/${tool}"
        done
        install -Dm755 files/keel-swap-check "%{install-root}%{libexecdir}/keel-k3s/swap-check"
        install -Dm644 -t "%{install-root}%{indep-libdir}/systemd/system" files/k3s.service files/k3s-agent.service
        install -Dm644 files/80-keel-k3s.preset "%{install-root}%{indep-libdir}/systemd/system-preset/80-keel-k3s.preset"
        install -Dm644 files/keel-k3s-modules.conf "%{install-root}%{indep-libdir}/modules-load.d/keel-k3s.conf"
        install -Dm644 files/61-keel-k3s.sysctl.conf "%{install-root}%{indep-libdir}/sysctl.d/61-keel-k3s.conf"
        install -Dm644 files/keel-networkmanager.conf "%{install-root}%{indep-libdir}/NetworkManager/conf.d/keel-k3s.conf"
        install -d "%{install-root}%{datadir}/licenses/keel/k3s"
        printf 'Apache-2.0 (https://github.com/k3s-io/k3s/blob/master/LICENSE)\n' >"%{install-root}%{datadir}/licenses/keel/k3s/LICENSE"
