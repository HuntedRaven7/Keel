# The Tailscale sysext (issue #19): tailscaled and tailscale from the official
# static tarball at pkgs.tailscale.com (sha256 checked against the .sha256 file
# published next to it). Image name: keel-tailscale (`ujust tailscale`).
# The unit is files/tailscale/tailscaled.service, disabled by preset.
# To bump: change tailscale-version, both URLs and both refs.
kind: manual

(@): include/sysext-release.yml

variables:
  tailscale-version: 1.106.6
  extension: keel-tailscale
  extension-version: '%{tailscale-version}'

sources:
  - kind: tar
    directory: tailscale
    (?):
      - arch == "x86_64":
          url: tailscale_pkgs:tailscale_1.106.6_amd64.tgz
          ref: c5913f5e0ffe507759df6bdc318c6668b808dd798dd48ccdb085403c3b702eb7
      - arch == "aarch64":
          url: tailscale_pkgs:tailscale_1.106.6_arm64.tgz
          ref: 76acc25127c51ea02241030e996e986144d8b9e1097140bba84bd37853ed0c28
  - kind: local
    path: files/tailscale

config:
  build-commands:
    - |
      chmod +x tailscale/tailscale tailscale/tailscaled
      out="$(./tailscale/tailscale version)"
      case "${out}" in
        "%{tailscale-version}"*) ;;
        *) echo "tailscale reports '${out}', expected %{tailscale-version}" >&2; exit 1 ;;
      esac
  install-commands:
    (>):
      - |
        install -Dm755 -t "%{install-root}%{bindir}" tailscale/tailscale tailscale/tailscaled
        install -Dm644 -t "%{install-root}%{indep-libdir}/systemd/system" tailscaled.service
        install -Dm644 80-tailscale.preset "%{install-root}%{indep-libdir}/systemd/system-preset/80-tailscale.preset"
        install -Dm644 NOTICE "%{install-root}%{datadir}/licenses/keel-tailscale/NOTICE"
