# The NetBird sysext (issue #20): the netbird client (CLI and daemon in one
# binary) from the official GitHub release. No UI, no server and no enrollment
# scripts. Image name: keel-netbird (`ujust netbird`). The unit is
# files/netbird/netbird.service (from Dakota, with an [Install] section),
# disabled by preset.
# To bump: change netbird-version, both URLs and both refs (the release's
# netbird_<version>_checksums.txt lists them).
kind: manual

(@): include/sysext-release.yml

variables:
  netbird-version: 0.85.2
  extension: keel-netbird
  extension-version: '%{netbird-version}'

sources:
  - kind: tar
    base-dir: ''
    directory: netbird
    (?):
      - arch == "x86_64":
          url: github_files:netbirdio/netbird/releases/download/v0.85.2/netbird_0.85.2_linux_amd64.tar.gz
          ref: 1bc4c4c2349919c64a3686df5c92ce4dd562a1d612d43d2af55035c656d0bf00
      - arch == "aarch64":
          url: github_files:netbirdio/netbird/releases/download/v0.85.2/netbird_0.85.2_linux_arm64.tar.gz
          ref: 121dc48ff07169745eba05af2466d2fdb554266d347ea5a7fcfd72a9175968b9
  - kind: local
    path: files/netbird

config:
  build-commands:
    - |
      chmod +x netbird/netbird
      out="$(HOME=/tmp ./netbird/netbird version)"
      if [ "${out}" != "%{netbird-version}" ]; then
        echo "netbird reports '${out}', expected %{netbird-version}" >&2
        exit 1
      fi
  install-commands:
    (>):
      - |
        install -Dm755 -t "%{install-root}%{bindir}" netbird/netbird
        install -Dm644 -t "%{install-root}%{datadir}/licenses/keel-netbird" netbird/LICENSE netbird/LICENSES/*.txt
        install -Dm644 -t "%{install-root}%{indep-libdir}/systemd/system" netbird.service
        install -Dm644 80-netbird.preset "%{install-root}%{indep-libdir}/systemd/system-preset/80-netbird.preset"
