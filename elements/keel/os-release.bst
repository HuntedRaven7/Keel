# Keel's /usr/lib/os-release and /usr/share/ublue-os/image-info.json, adapted
# from Dakota's include/os-release.yml (and tuna-os/bst-image-template).
# elements/dakota.bst puts this element in place of Dakota's
# oci/os-release.bst, so only the elements that stage it rebuild: the stacks
# and the image assembly.
#
# IMAGE_REF is what Bluefin's update tools read to find the image the system
# follows. It is "unverified" until the signing policy lands with the CI work
# (#4); switch to ostree-image-signed then.
# VERSION_ID and IMAGE_VERSION stay "0" here; `just export` writes the build
# date into them (see Containerfile).
#
# SYSEXT_LEVEL is the sysext match key (ADR 0005, issue #5). Its value is the
# variable sysext-level in include/keel.yml. ID stays "keel".
#
# The project option image_variant (project.conf) selects the identity:
# keel-image-repo, and so IMAGE_ID, IMAGE_NAME, IMAGE_REF and image-info.json,
# and keel-image-pretty-name, which is PRETTY_NAME. ID and SYSEXT_LEVEL do not
# depend on it, so the NVIDIA image accepts the sysexts of the plain image.
# The plain image's output is the same as before the option existed.
kind: manual

build-depends:
  - dakota.bst:core/sandbox-tools.bst

depends:
  - freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  strip-binaries: ""

environment:
  IMAGE_NAME: "%{keel-image-repo}"
  IMAGE_VENDOR: "%{keel-image-owner}"
  IMAGE_REF: "ostree-unverified-registry:docker://ghcr.io/%{keel-image-owner}/%{keel-image-repo}"
  IMAGE_FLAVOR: "main"
  # image-info.json only: the real tag is known at runtime, not build time
  # (one digest is published as :testing and promoted to :stable).
  IMAGE_TAG: "latest"
  VERSION_ID: "0"
  IMAGE_VERSION: "0"

  IMAGE_PRETTY_NAME: "%{keel-image-title}"
  PRETTY_NAME: "%{keel-image-pretty-name}"
  VENDOR_NAME: "%{keel-image-vendor}"
  VENDOR_URL: "%{keel-image-url}"
  HOME_URL: "%{keel-image-url}"
  DOCUMENTATION_URL: "%{keel-image-url}/tree/testing/docs"
  SUPPORT_URL: "%{keel-image-url}/issues"
  BUG_SUPPORT_URL: "%{keel-image-url}/issues"
  CODE_NAME: "Keel"
  ID: "keel"
  SYSEXT_LEVEL: "%{sysext-level}"

config:
  build-commands:
    - mkdir -p %{install-root}%{indep-libdir}/
    - |
      cat >"%{install-root}%{indep-libdir}/os-release" <<EOF
      NAME="${IMAGE_PRETTY_NAME}"
      ID="${ID}"
      ID_LIKE="org.gnome.os"
      VERSION_CODENAME="${CODE_NAME}"
      PRETTY_NAME="${PRETTY_NAME}"
      VENDOR_NAME="${VENDOR_NAME}"
      VENDOR_URL="${VENDOR_URL}"
      BUG_REPORT_URL="${BUG_SUPPORT_URL}"
      HOME_URL="${HOME_URL}"
      DOCUMENTATION_URL="${DOCUMENTATION_URL}"
      SUPPORT_URL="${SUPPORT_URL}"
      DEFAULT_HOSTNAME="${ID}"
      IMAGE_ID="${IMAGE_NAME}"
      IMAGE_NAME="${IMAGE_NAME}"
      IMAGE_VENDOR="${IMAGE_VENDOR}"
      IMAGE_REF="${IMAGE_REF}"
      IMAGE_FLAVOR="${IMAGE_FLAVOR}"
      VERSION_ID="${VERSION_ID}"
      IMAGE_VERSION="${IMAGE_VERSION}"
      SYSEXT_LEVEL="${SYSEXT_LEVEL}"
      EOF
      mkdir -p %{install-root}%{sysconfdir}/
      ln -sf ../usr/lib/os-release %{install-root}%{sysconfdir}/os-release

    - |
      # umotd and uwelcome take the first NAME="..." match as the OS name, so
      # NAME= must precede PRETTY_NAME=, VENDOR_NAME= and IMAGE_NAME=. The
      # sandbox has only bash and coreutils, so no sed or grep here.
      first=""
      while IFS= read -r line; do
        case "${line}" in *NAME=\"*) first="${line}"; break ;; esac
      done <"%{install-root}%{indep-libdir}/os-release"
      if [ "${first}" != "NAME=\"${IMAGE_PRETTY_NAME}\"" ]; then
        echo "ERROR: os-release must list NAME= before any other *NAME= field" >&2
        exit 1
      fi

    - mkdir -p "%{install-root}%{datadir}/ublue-os"
    - |
      cat >"%{install-root}%{datadir}/ublue-os/image-info.json" <<EOF
      {
        "image-name": "${IMAGE_NAME}",
        "image-ref": "${IMAGE_REF}",
        "image-flavor": "${IMAGE_FLAVOR}",
        "image-vendor": "${IMAGE_VENDOR}",
        "image-tag": "${IMAGE_TAG}"
      }
      EOF
