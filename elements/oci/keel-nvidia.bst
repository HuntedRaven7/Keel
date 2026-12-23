# The Keel NVIDIA image, ghcr.io/huntedraven7/keel-nvidia (issue #7, ADR 0003):
# oci/keel-base.bst, the same root file system as oci/keel.bst, plus one
# overlay layer, nvidia/overlay.bst, in place of the boot layer that
# oci/keel.bst appends. The overlay holds Dakota's boot layer (kernel,
# initramfs), the signed NVIDIA open kernel modules with a depmod over both, the
# userspace driver, the container toolkit and the NVIDIA configuration.
#
# This is the composition mechanism for variants (docs/nvidia.md): a variant
# does not copy the image definition. It reuses oci/keel-base.bst and adds one
# overlay layer, as Dakota's boot layer is added. keel/extra.bst stays empty
# because it feeds every image, the plain one too.
#
# Same assembly as oci/keel.bst, with two differences: the overlay's allowed
# paths are computed from the overlay instead of listed (see
# files/nvidia/overlay/overlay_prefixes.py), and there is no Secure Boot
# chain from Dakota in it. ownership-variant stays "default" because
# finalize-overlay requires the overlay to have its base's variant.
#
# BUILD ONLY THROUGH `just build-nvidia`, or with the signing key in place:
# nvidia/signed-modules.bst fails without files/nvidia/signing/private/
# keel-nvidia-signing.key (docs/nvidia.md).
kind: script

build-depends:
  - dakota.bst:core/sandbox-tools.bst
  - freedesktop-sdk.bst:components/oci-builder.bst
  - filename: oci/keel-base.bst
    config:
      location: /base
  - filename: nvidia/overlay.bst
    config:
      location: /overlay-layer
  - filename: oci/chunkah/keel-nvidia.bst
    config:
      location: /ownership
  - filename: dakota.bst:oci/chunkah-metadata-tool.bst
    config:
      location: /ownership-tool
  - filename: dakota.bst:oci/oci-append-layer-tool.bst
    config:
      location: /append-tool
  - filename: nvidia/overlay-tools.bst
    config:
      location: /overlay-tools

variables:
  ownership-variant: default

config:
  commands:
    # The identity in os-release and the OCI labels comes from the project
    # option image_variant, which the base image already carries. Without it
    # the image would say "keel" while it is keel-nvidia.
    - |
      if [ "%{image-variant}" != keel-nvidia ]; then
        echo "FATAL: build this image with --option image_variant keel-nvidia (just build-nvidia does)" >&2
        exit 1
      fi

    # Dakota's NVIDIA driver element downloads the x86_64 installer only.
    - |
      if [ "%{arch}" != x86_64 ]; then
        echo "FATAL: the NVIDIA image is x86_64 only (Dakota's driver element has no aarch64 source)" >&2
        exit 1
      fi

    - |
      python3 /append-tool/oci-append-tool/oci_append_layer.py \
        --base /base --upper /overlay-layer --output "%{install-root}" \
        --comment "Import Keel NVIDIA layer"

    # finalize-overlay accepts only the paths that it is told to allow, so the
    # allowed list is the overlay's own content, after a check that the overlay
    # replaces nothing in the base except the linker cache. The module tree is one
    # prefix. Without this check the overlay could overwrite a base file silently.
    - |
      set -eu
      mapfile -t prefixes < <(python3 /overlay-tools/overlay-tools/overlay_prefixes.py \
        --overlay /overlay-layer \
        --base-sidecar /base/.dakota/ownership-final.json \
        --tree /usr/lib/modules \
        --replace /etc/ld.so.cache)
      allow=()
      for prefix in "${prefixes[@]}"; do
        allow+=(--allow-prefix "$prefix")
      done
      python3 /ownership-tool/ownership-tool/ownership_metadata.py finalize-overlay \
        --layout "%{install-root}" --base-layout /base \
        --base-sidecar /base/.dakota/ownership-final.json \
        --overlay-basis /ownership/ownership/basis.json \
        "${allow[@]}" \
        --require-base-path /usr/bin/grep \
        --require-base-path /usr/bin/sh \
        --require-base-path /usr/bin/rm \
        --arch "%{go-arch}" --variant "%{ownership-variant}" \
        --output /ownership/final.json
      mkdir -p "%{install-root}/.dakota"
      cp /ownership/final.json "%{install-root}/.dakota/ownership-final.json"
