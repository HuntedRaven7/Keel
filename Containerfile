# Post-process stage for the Keel image. BuildStream builds the image
# (oci/keel.bst, see docs/base-image.md); this file only does what BuildStream
# cannot know at build time. `just export` builds it over the checked-out
# BuildStream OCI image:
#
#   podman build --squash-all -f Containerfile --build-arg BASE=<image id> ...
#
# 1. writes the build date into /usr/lib/os-release (VERSION_ID, IMAGE_VERSION),
#    keeping the mtimes that chunkah's layer plan depends on;
# 2. sets the org.opencontainers.image.* labels that depend on the build
#    (version here; created and revision as `--label` flags from the caller);
# 3. squashes (--squash-all, by the caller) into one layer so that chunkah
#    (`just chunkify`) can re-split the image into one layer per component.
#
# Rechunking itself is not a Containerfile step: chunkah needs the ownership
# manifest from the BuildStream build, which `just chunkify` mounts as xattrs.
# Keep this file free of package installs: the image content comes from
# BuildStream elements only.
ARG BASE=scratch
FROM ${BASE}

# Build date, written into os-release and the version label. `just export`
# passes it (OCI_IMAGE_VERSION, default: the build date, YYYYMMDD).
ARG IMAGE_VERSION=0

# Title and description of the image. The defaults are the plain image's. `just
# export` passes the values of the BuildStream image's own labels, so the NVIDIA
# image (project option image_variant) keeps its title.
ARG IMAGE_TITLE="Keel"
ARG IMAGE_DESCRIPTION="A headless homelab server image, as simple as Ubuntu"

# Static labels also live in oci/keel-base.bst (build-oci). They are repeated
# here because --squash-all keeps the labels of this file, and so a Containerfile
# build alone yields a complete label set.
LABEL org.opencontainers.image.title="${IMAGE_TITLE}" \
      org.opencontainers.image.description="${IMAGE_DESCRIPTION}" \
      org.opencontainers.image.vendor="HuntedRaven7" \
      org.opencontainers.image.url="https://github.com/HuntedRaven7/Keel" \
      org.opencontainers.image.source="https://github.com/HuntedRaven7/Keel" \
      org.opencontainers.image.documentation="https://github.com/HuntedRaven7/Keel/tree/testing/docs" \
      org.opencontainers.image.licenses="Apache-2.0" \
      containers.bootc="1" \
      org.opencontainers.image.version="${IMAGE_VERSION}"
# org.opencontainers.image.created and .revision are added by `just export` as
# `--label` flags, only when OCI_IMAGE_CREATED / OCI_IMAGE_REVISION are set.

# Keep the mtimes of os-release and /usr/lib: chunkah's layers stay the same
# when only the date changes.
RUN OS_RELEASE_MTIME="$(stat -c %y /usr/lib/os-release)" \
 && USR_LIB_MTIME="$(stat -c %y /usr/lib)" \
 && sed -i "s/^VERSION_ID=.*/VERSION_ID=\"${IMAGE_VERSION}\"/" /usr/lib/os-release \
 && sed -i "s/^IMAGE_VERSION=.*/IMAGE_VERSION=\"${IMAGE_VERSION}\"/" /usr/lib/os-release \
 && touch -d "$OS_RELEASE_MTIME" /usr/lib/os-release \
 && touch -d "$USR_LIB_MTIME" /usr/lib
