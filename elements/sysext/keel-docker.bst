# The Docker sysext (issues #15, #16): Docker Engine, containerd, runc, Compose
# and Buildx from the official static releases, plus the rootless extras
# (dockerd-rootless.sh, dockerd-rootless-setuptool.sh, rootlesskit).
# Adapted from Dakota's elements/bluefin/docker.bst (projectbluefin/dakota#2206,
# MIT). Image name: keel-docker (`ujust docker`). See docs/sysexts-build.md.
#
# Every source is pinned by sha256. To bump Docker, edit docker-version, the
# four docker_static URLs and refs, and check the Compose and Buildx pins below
# against their release pages (checksums.txt). The build fails when the
# unpacked dockerd does not report docker-version.
kind: manual

(@): include/sysext-release.yml

variables:
  docker-version: 29.10.2
  extension: keel-docker
  extension-version: '%{docker-version}'

sources:
  # Engine, containerd, runc, docker-init, docker-proxy, docker CLI.
  - kind: tar
    directory: docker
    (?):
      - arch == "x86_64":
          url: docker_static:x86_64/docker-29.10.2.tgz
          ref: 6813af07af22b513006ef8c5a06ce9de8e19342274fdd300999ebd11ef5501d9
      - arch == "aarch64":
          url: docker_static:aarch64/docker-29.10.2.tgz
          ref: 99b00c61e432feedd1c723fb95c9d8b639e7d46948d527346764f467611d205f
  # dockerd-rootless.sh, dockerd-rootless-setuptool.sh, rootlesskit.
  - kind: tar
    directory: rootless
    (?):
      - arch == "x86_64":
          url: docker_static:x86_64/docker-rootless-extras-29.10.2.tgz
          ref: 6d5c1ca19b94d47a7fe07af0156fb1a228728880d2a45baaa013afa39bf2d200
      - arch == "aarch64":
          url: docker_static:aarch64/docker-rootless-extras-29.10.2.tgz
          ref: 9cdadfde2a77c27308ed06d0b610e9ddaf8b21449cb38f99f674020de91fc932
  - kind: remote
    filename: docker-compose
    (?):
      - arch == "x86_64":
          url: github_files:docker/compose/releases/download/v5.8.1/docker-compose-linux-x86_64
          ref: cf2713394ca63900da5d00e0be12045634cea93a504e1ab2f2ae24eed7f2d359
      - arch == "aarch64":
          url: github_files:docker/compose/releases/download/v5.8.1/docker-compose-linux-aarch64
          ref: e169103deb35aa6633a78eca0a2a0658275d573dd689a33c839c71badfa00cce
  - kind: remote
    filename: docker-buildx
    (?):
      - arch == "x86_64":
          url: github_files:docker/buildx/releases/download/v0.39.1/buildx-v0.39.1.linux-amd64
          ref: 903090816da68f8bc1a2ff5346dd163a5adacfce4548d003c75df42cd47a9bf4
      - arch == "aarch64":
          url: github_files:docker/buildx/releases/download/v0.39.1/buildx-v0.39.1.linux-arm64
          ref: 05c88e0f9152825e609a1cdb391faf14d5f94d23d071eaecb87bae69d98da8b8
  - kind: local
    path: files/docker

config:
  build-commands:
    - |
      chmod +x docker/dockerd docker-compose docker-buildx
      out="$(./docker/dockerd --version)"
      case "${out}" in
        *"version %{docker-version},"*) ;;
        *) echo "dockerd reports '${out}', expected %{docker-version}" >&2; exit 1 ;;
      esac
  install-commands:
    (>):
      - |
        for bin in docker dockerd containerd containerd-shim-runc-v2 ctr runc docker-init docker-proxy; do
          install -Dm755 "docker/${bin}" "%{install-root}%{bindir}/${bin}"
        done
        for bin in dockerd-rootless.sh dockerd-rootless-setuptool.sh rootlesskit; do
          install -Dm755 "rootless/${bin}" "%{install-root}%{bindir}/${bin}"
        done
        install -Dm755 docker-compose "%{install-root}%{libexecdir}/docker/cli-plugins/docker-compose"
        install -Dm755 docker-buildx "%{install-root}%{libexecdir}/docker/cli-plugins/docker-buildx"
      - |
        unit="%{install-root}%{indep-libdir}/systemd"
        install -Dm644 -t "${unit}/system" docker.socket docker.service containerd.service keel-docker-setup.service
        install -Dm644 docker-rootless.service "${unit}/user/docker.service"
        install -Dm644 80-docker.preset "${unit}/system-preset/80-docker.preset"
        install -Dm644 80-docker-user.preset "${unit}/user-preset/80-docker.preset"
        install -Dm644 docker-sysusers.conf "%{install-root}%{indep-libdir}/sysusers.d/docker.conf"
        install -Dm644 docker-tmpfiles.conf "%{install-root}%{indep-libdir}/tmpfiles.d/docker.conf"
        install -Dm644 docker-modules.conf "%{install-root}%{indep-libdir}/modules-load.d/docker.conf"
        install -Dm644 60-docker.conf "%{install-root}%{indep-libdir}/sysctl.d/60-docker.conf"
      - |
        install -Dm644 NOTICE "%{install-root}%{datadir}/licenses/keel-docker/NOTICE"
