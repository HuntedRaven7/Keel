# Build the Keel image on your own machine. CI calls the same recipes
# (#4). `just` lists them. See docs/base-image.md.
#
# Recipes adapted from tuna-os/bst-image-template (MIT).
# List the recipes
[group('info')]
default:
    @just --list

# ── Configuration ─────────────────────────────────────────────────────
export image_name := env("BUILD_IMAGE_NAME", "keel")
export image_tag := env("BUILD_IMAGE_TAG", "latest")
bst_target := env("BST_TARGET", "oci/keel.bst")

# The BuildStream container. CI must use the same digest (#4).
export bst2_image := env("BST2_IMAGE", "registry.gitlab.com/freedesktop-sdk/infrastructure/freedesktop-sdk-docker-images/bst2@sha256:ca6001c4fb10ddab1a6d48d50f781e09bcf9525321338ab2935962dd4f5196cc")

# tuna-os/bst-ci, for chunkify.sh. Keep it equal to the multirunner-build.yml
# pin in the CI workflow (#4). Renovate or `git ls-remote` can move it.
bst_ci_commit := "2daee3ba91e6bbbd274fe3ceaeb028011b9d8e14"

# EXPORT_DROP_BST_CACHE=1 drops the BuildStream cache during `just export`
# before the squash (CI runners do not have room for both).
# OCI labels that CI sets
export OCI_IMAGE_CREATED := env("OCI_IMAGE_CREATED", "")
export OCI_IMAGE_REVISION := env("OCI_IMAGE_REVISION", "")
export OCI_IMAGE_VERSION := env("OCI_IMAGE_VERSION", "")

# ── BuildStream ───────────────────────────────────────────────────────
# Examples:
#   just bst show oci/keel.bst
#   just bst build keel/hardware.bst
#   BST_FLAGS="--no-interactive --config /src/buildstream-ci.conf" just bst build oci/keel.bst
# Run any bst command in the bst2 container (needs podman)
[group('dev')]
bst *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p "${HOME}/.cache/buildstream"
    FLAGS="${BST_FLAGS:---no-interactive}"
    # shellcheck disable=SC2086
    podman run --rm --privileged --device /dev/fuse --network=host \
        -v "{{ justfile_directory() }}:/src:rw" \
        -v "${HOME}/.cache/buildstream:/root/.cache/buildstream:rw" \
        -w /src "${bst2_image}" \
        bash -c 'ulimit -n 1048576 || true; exec bst "$@"' bst $FLAGS {{ ARGS }}

# ── Check ─────────────────────────────────────────────────────────────
# Resolve the whole element graph without building anything. Fetches the
# junction sources (Dakota, gnome-build-meta, freedesktop-sdk) on first run.
# Fails on a missing element, a bad variable or a missing overlay directory
# (files/hardware, files/network, files/userland, files/just).

# Resolve the element graph without building (bst show), then compare
# sysext-level with the freedesktop-sdk branch that Dakota tracks
[group('test')]
check: && check-sysext-level
    just bst show {{ bst_target }}

# SYSEXT_LEVEL (include/keel.yml) must equal the freedesktop-sdk branch that
# Dakota's junction tracks (`track: freedesktop-sdk-26.08*`), because the
# sysext match key re-keys with that branch. Reads the junction that
# `bst show` staged under .bst/.

# Check that sysext-level matches Dakota's freedesktop-sdk branch
[group('test')]
check-sysext-level:
    #!/usr/bin/env bash
    set -euo pipefail
    level=$(sed -n "s/^ *sysext-level: *'\{0,1\}\([0-9.]*\)'\{0,1\} *$/\1/p" include/keel.yml)
    f=$(find .bst/staged-junctions/dakota.bst -maxdepth 3 -path '*/elements/freedesktop-sdk.bst' -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -1 | cut -d' ' -f2- || true)
    [ -n "$level" ] || { echo "check-sysext-level: no sysext-level in include/keel.yml" >&2; exit 1; }
    [ -n "$f" ] || { echo "check-sysext-level: Dakota junction not staged; run 'just check' first" >&2; exit 1; }
    branch=$(sed -n 's/^ *track: *freedesktop-sdk-\([0-9][0-9.]*[0-9]\).*/\1/p' "$f" | head -1)
    if [ "$branch" != "$level" ]; then
        echo "check-sysext-level: sysext-level is '${level}' but Dakota tracks freedesktop-sdk '${branch}'" >&2
        exit 1
    fi
    echo "sysext-level ${level} matches freedesktop-sdk ${branch}"

# The elements that no public cache has are the ones that you build;
# everything else is a download. Queries the remote caches.

# Show which elements of the image you would build
[group('test')]
check-cache target=bst_target:
    #!/usr/bin/env bash
    set -euo pipefail
    trap 'rm -f .bst-artifact-show.txt' EXIT
    just bst artifact show --deps all "{{ target }}" 2>/dev/null \
        | grep -v '^\[' > .bst-artifact-show.txt || true
    echo "Elements by state:"
    awk 'NF {print $1, ($1 == "not" ? $2 : "")}' .bst-artifact-show.txt | sort | uniq -c
    echo
    echo "To build:"
    awk '$1 == "not" && $2 == "cached" {print "  " $3}' .bst-artifact-show.txt

# ── Build ─────────────────────────────────────────────────────────────
# Build the image and load it into podman as localhost/<image_name>:<image_tag>
[group('build')]
build: (bst "build" bst_target) export

# Check the BuildStream OCI image out, run the Containerfile over it (os-release
# date, labels, squash) and bind the ownership manifest to the image ID for
# `just chunkify`. Needs sudo: bootc wants the image in root's podman store.

# Load the built image into the rootful podman store
[group('build')]
export: dakota-tools
    #!/usr/bin/env bash
    set -euo pipefail
    SUDO_CMD=""
    if [ "$(id -u)" -ne 0 ]; then SUDO_CMD="sudo"; fi
    FINAL_NAME="${image_name}"
    FINAL_TAG="${image_tag}"

    echo "==> Exporting {{ bst_target }} to ${FINAL_NAME}:${FINAL_TAG}..."
    rm -rf .build-out .build-ownership-source
    just bst artifact checkout {{ bst_target }} --directory /src/.build-out
    SIDECAR=.build-out/.dakota/ownership-final.json
    if [ ! -f "$SIDECAR" ] || [ -L "$SIDECAR" ]; then
        echo "ERROR: {{ bst_target }} did not produce an ownership sidecar" >&2
        exit 1
    fi
    mkdir -p .build-ownership-source
    cp --no-dereference "$SIDECAR" .build-ownership-source/ownership-final.json
    if [ "${EXPORT_DROP_BST_CACHE:-}" = "1" ]; then
        # CI: the squash below does not fit on the runner beside the cache.
        $SUDO_CMD rm -rf "${HOME}/.cache/buildstream"
    fi

    IMAGE_ID=$($SUDO_CMD podman pull -q oci:.build-out)
    IMAGE_ID=${IMAGE_ID#sha256:}
    [[ "$IMAGE_ID" =~ ^[0-9a-f]{64}$ ]] || { echo "ERROR: bad image ID: $IMAGE_ID" >&2; exit 1; }
    mv .build-ownership-source/ownership-final.json ".build-ownership-source/${IMAGE_ID}.json"
    rm -rf .build-out

    DATE_TAG="$(date -u +%Y%m%d)"
    # The title and description come from the BuildStream image's labels, so
    # the NVIDIA variant (option image_variant) keeps its own.
    IMAGE_LABELS=$($SUDO_CMD podman image inspect --format '{{ "{{" }}index .Labels "org.opencontainers.image.title"{{ "}}" }}|{{ "{{" }}index .Labels "org.opencontainers.image.description"{{ "}}" }}' "$IMAGE_ID")
    IDENTITY_ARGS=()
    if [ -n "${IMAGE_LABELS%%|*}" ] && [ -n "${IMAGE_LABELS#*|}" ]; then
        IDENTITY_ARGS+=(--build-arg "IMAGE_TITLE=${IMAGE_LABELS%%|*}" --build-arg "IMAGE_DESCRIPTION=${IMAGE_LABELS#*|}")
    fi
    LABEL_ARGS=()
    if [ -n "${OCI_IMAGE_CREATED}" ]; then
        LABEL_ARGS+=(--label "org.opencontainers.image.created=${OCI_IMAGE_CREATED}")
    fi
    if [ -n "${OCI_IMAGE_REVISION}" ]; then
        LABEL_ARGS+=(--label "org.opencontainers.image.revision=${OCI_IMAGE_REVISION}")
    fi

    $SUDO_CMD podman build --pull=never --security-opt label=type:unconfined_t --squash-all \
        -f Containerfile \
        --build-arg "BASE=${IMAGE_ID}" \
        --build-arg "IMAGE_VERSION=${OCI_IMAGE_VERSION:-$DATE_TAG}" \
        "${IDENTITY_ARGS[@]}" \
        "${LABEL_ARGS[@]}" \
        --iidfile .build-ownership-source/final-image-id -t "${FINAL_NAME}:${FINAL_TAG}" .
    $SUDO_CMD podman rmi "$IMAGE_ID" || true

    FINAL_IMAGE_ID=$(cat .build-ownership-source/final-image-id)
    FINAL_IMAGE_ID=${FINAL_IMAGE_ID#sha256:}
    [[ "$FINAL_IMAGE_ID" =~ ^[0-9a-f]{64}$ ]] || { echo "ERROR: bad final image ID" >&2; exit 1; }
    OWNERSHIP_DIR=".build-ownership/${FINAL_IMAGE_ID}"
    rm -rf "$OWNERSHIP_DIR"
    mkdir -p "$OWNERSHIP_DIR"
    cp ".build-ownership-source/${IMAGE_ID}.json" "$OWNERSHIP_DIR/ownership-source.json"
    MOUNT=$($SUDO_CMD podman image mount "$FINAL_IMAGE_ID")
    cleanup() { $SUDO_CMD podman image umount "$FINAL_IMAGE_ID" >/dev/null 2>&1 || true; }
    trap cleanup EXIT
    ARCH=$($SUDO_CMD podman image inspect --format '{{ "{{" }}.Architecture{{ "}}" }}' "$FINAL_IMAGE_ID")
    $SUDO_CMD python3 scripts/ownership_metadata.py rebind-exported \
        --root "$MOUNT" --sidecar "$OWNERSHIP_DIR/ownership-source.json" \
        --image-id "$FINAL_IMAGE_ID" --arch "$ARCH" --variant default \
        --output "$OWNERSHIP_DIR/ownership-final.json" \
        --manifest "$OWNERSHIP_DIR/fakecap-manifest.tsv"
    if [ -n "$SUDO_CMD" ]; then
        $SUDO_CMD chown --reference="$OWNERSHIP_DIR" \
            "$OWNERSHIP_DIR/ownership-final.json" "$OWNERSHIP_DIR/fakecap-manifest.tsv"
    fi
    printf '%s\n' "$FINAL_IMAGE_ID" > "$OWNERSHIP_DIR/image-id"
    cleanup
    trap - EXIT
    rm -rf .build-ownership-source
    echo "==> Loaded ${FINAL_NAME}:${FINAL_TAG}"

# Rechunk: split the exported image into one layer per component (chunkah),
# so that an update downloads only the components that changed. Uses
# tuna-os/bst-ci's chunkify.sh, pinned by bst_ci_commit.

# Rechunk the exported image: one layer per component (chunkah)
[group('build')]
chunkify image_ref=("localhost/" + image_name + ":" + image_tag): dakota-tools
    #!/usr/bin/env bash
    set -euo pipefail
    dir="${HOME}/.cache/bst-ci/{{ bst_ci_commit }}"
    if [ ! -x "$dir/scripts/chunkify.sh" ]; then
        rm -rf "$dir"; git init -q "$dir"
        git -C "$dir" fetch -q --depth 1 https://github.com/tuna-os/bst-ci "{{ bst_ci_commit }}"
        git -C "$dir" checkout -q FETCH_HEAD
    fi
    "$dir/scripts/chunkify.sh" --project-dir "{{ justfile_directory() }}" "{{ image_ref }}"

# scripts/ownership_metadata.py and files/fakecap/fakecap-restore.c are not
# committed here (they are in .gitignore), so they always match the Dakota
# that elements/dakota.bst pins.

# Fetch Dakota's export tools at the junction's commit
[group('dev')]
dakota-tools:
    #!/usr/bin/env bash
    set -euo pipefail
    url=$(sed -n 's/^ *url: *//p' elements/dakota.bst | head -1)
    sha=$(sed -n 's/^ *ref: *//p' elements/dakota.bst | head -1)
    stamp=".cache/dakota-tools.${sha}"
    if [ -f "$stamp" ] && [ -f scripts/ownership_metadata.py ] && [ -f files/fakecap/fakecap-restore.c ]; then
        exit 0
    fi
    mkdir -p .cache
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    curl -fsSL "$url" -o "$tmp/dakota.tar.gz"
    echo "${sha}  $tmp/dakota.tar.gz" | sha256sum -c --quiet
    tar -xzf "$tmp/dakota.tar.gz" -C "$tmp" --strip-components=1 \
        --wildcards '*/scripts/ownership_metadata.py' '*/files/fakecap/fakecap-restore.c'
    mkdir -p scripts files/fakecap
    cp "$tmp/scripts/ownership_metadata.py" scripts/
    cp "$tmp/files/fakecap/fakecap-restore.c" files/fakecap/
    rm -f .cache/dakota-tools.* files/fakecap/fakecap-restore
    touch "$stamp"

# Move the Dakota junction (elements/dakota.bst) to the newest commit of
# Dakota's `testing` branch whose build.yml push run succeeded. That run filled
# Dakota's cache, so its elements download and only Keel's own elements build.
# Rewrites url and ref. Needs gh (authenticated), curl, sha256sum.
# Afterwards read docs/base-image.md, "Bumping the pin".

# Move the Dakota junction to Dakota's newest green commit
[group('dev')]
update-dakota:
    #!/usr/bin/env bash
    set -euo pipefail
    upstream=${DAKOTA_REPO:-projectbluefin/dakota}
    branch=${DAKOTA_BRANCH:-testing}
    sha=$(gh api \
        "repos/${upstream}/actions/workflows/build.yml/runs?branch=${branch}&event=push&status=success&per_page=1" \
        --jq '.workflow_runs[0].head_sha // empty')
    if ! [[ "$sha" =~ ^[0-9a-f]{40}$ ]]; then
        echo "update-dakota: no successful build.yml push run on ${upstream}@${branch}" >&2
        exit 1
    fi
    current=$(sed -n 's#^ *url: *https://github.com/[^/]*/[^/]*/archive/\([0-9a-f]\{40\}\)\.tar\.gz#\1#p' elements/dakota.bst)
    if [ "$current" = "$sha" ]; then
        echo "update-dakota: already at ${upstream}@${sha}"
        exit 0
    fi
    url="https://github.com/${upstream}/archive/${sha}.tar.gz"
    digest=$(curl -fsSL "$url" | sha256sum | cut -d' ' -f1)
    sed -i -E \
        -e "s#^( *url: *).*#\1${url}#" \
        -e "s#^( *ref:).*#\1 ${digest}#" \
        elements/dakota.bst
    echo "update-dakota: ${current:-none} -> ${sha}"

# ── Test ──────────────────────────────────────────────────────────────
# Lint the exported image with bootc's own checks
[group('test')]
lint image_ref=("localhost/" + image_name + ":" + image_tag):
    #!/usr/bin/env bash
    set -euo pipefail
    SUDO_CMD=""
    if [ "$(id -u)" -ne 0 ]; then SUDO_CMD="sudo"; fi
    $SUDO_CMD podman run --rm --pull=never "{{ image_ref }}" bootc container lint

# newuidmap and newgidmap need cap_setuid and cap_setgid (rootless Docker and
# Podman). elements/keel/capabilities.bst sets them; this reads the
# security.capability xattr back from the exported (or rechunked) image. The
# capability must be present, must not come from a setuid bit, and must be
# "ep" with exactly the two bits. The python snippet decodes the VFS cap blob
# (revision 2 or 3): flags in word 0 (bit 0 = effective), permitted and
# inheritable sets as 32-bit little-endian words.

# Check the file capabilities of newuidmap and newgidmap in the image
[group('test')]
check-caps image_ref=("localhost/" + image_name + ":" + image_tag):
    #!/usr/bin/env bash
    set -euo pipefail
    SUDO_CMD=""
    if [ "$(id -u)" -ne 0 ]; then SUDO_CMD="sudo"; fi
    id=$($SUDO_CMD podman image inspect --format '{{ "{{" }}.Id{{ "}}" }}' "{{ image_ref }}")
    mnt=$($SUDO_CMD podman image mount "$id")
    trap '$SUDO_CMD podman image umount "$id" >/dev/null 2>&1 || true' EXIT
    $SUDO_CMD python3 - "$mnt" <<'PY'
    import os, struct, sys
    root = sys.argv[1]
    want = (1 << 6) | (1 << 7)  # CAP_SETGID | CAP_SETUID
    bad = 0
    for name in ("newuidmap", "newgidmap"):
        path = os.path.join(root, "usr/bin", name)
        mode = os.lstat(path).st_mode
        try:
            blob = os.getxattr(path, "security.capability", follow_symlinks=False)
        except OSError:
            print(f"FAIL {name}: no security.capability")
            bad += 1
            continue
        magic, perm0, inh0 = struct.unpack_from("<III", blob)
        effective = magic & 1
        ok = effective == 1 and perm0 == want and inh0 == 0 and not mode & 0o6000
        print(f"{'ok  ' if ok else 'FAIL'} {name}: permitted={perm0:#x} effective={effective} mode={mode & 0o7777:04o}")
        bad += not ok
    sys.exit(1 if bad else 0)
    PY

# Pull a Keel image and build a debknife live ISO that installs it.
# Needs root, podman, git, live-build and debootstrap. Defaults to the pinned
# debknife commit in scripts/build-iso.sh; see docs/base-image.md for preseed knobs.
# Example: just iso ghcr.io/huntedraven7/keel:testing
[group('build')]
iso image="ghcr.io/huntedraven7/keel:testing":
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ justfile_directory() }}/scripts/build-iso.sh" "{{ image }}"

# Boot a Keel disk image in QEMU with UEFI.
# Optional; not part of CI. Needs qemu-system and OVMF. Ctrl-A X quits.
# Example: just run-vm out/keel.qcow2

# Boot a Keel qcow2 in QEMU (optional)
[group('test')]
run-vm disk ram="4096" cpus="2":
    #!/usr/bin/env bash
    set -euo pipefail
    [ -f "{{ disk }}" ] || { echo "run-vm: no such disk image: {{ disk }}" >&2; exit 1; }
    case "$(uname -m)" in
        x86_64)  qemu=qemu-system-x86_64; machine=q35;;
        aarch64) qemu=qemu-system-aarch64; machine=virt;;
        *) echo "run-vm: unsupported host $(uname -m)" >&2; exit 1;;
    esac
    command -v "$qemu" >/dev/null || { echo "run-vm: $qemu not found" >&2; exit 1; }
    fw=""
    for f in /usr/share/OVMF/OVMF_CODE.fd /usr/share/edk2/ovmf/OVMF_CODE.fd /usr/share/edk2/x64/OVMF_CODE.4m.fd \
             /usr/share/AAVMF/AAVMF_CODE.fd /usr/share/edk2/aarch64/QEMU_EFI-pflash.raw; do
        [ -f "$f" ] && { fw="$f"; break; }
    done
    [ -n "$fw" ] || { echo "run-vm: no UEFI firmware (OVMF/AAVMF) found" >&2; exit 1; }
    accel=tcg
    [ -r /dev/kvm ] && [ -w /dev/kvm ] && accel=kvm
    exec "$qemu" -machine "$machine" -accel "$accel" -cpu max -m "{{ ram }}" -smp "{{ cpus }}" \
        -drive if=pflash,format=raw,readonly=on,file="$fw" \
        -drive file="{{ disk }}",if=virtio,format=qcow2 \
        -nic user,model=virtio-net-pci,hostfwd=tcp::2222-:22 \
        -nographic

# Delete the build outputs (not the BuildStream cache)
[group('dev')]
clean:
    rm -rf .build-out .build-ownership .build-ownership-source .bst logs

# ── NVIDIA variant (#7) ───────────────────────────────────────────────
# ghcr.io/huntedraven7/keel-nvidia: oci/keel-nvidia.bst, the base image plus
# one overlay layer. It needs files/nvidia/signing/private/keel-nvidia-signing.key
# and keel-nvidia-signing.crt. For a local test build, create a throwaway pair:
#   files/nvidia/signing/keygen.sh --local
# CI writes the real key from a secret and builds with no push remotes
# (docs/nvidia.md, "How CI builds the image").

# Build the NVIDIA image and load it into podman as localhost/keel-nvidia:latest
[group('build')]
build-nvidia:
    BST_FLAGS="${BST_FLAGS:---no-interactive} --option image_variant keel-nvidia" BST_TARGET=oci/keel-nvidia.bst BUILD_IMAGE_NAME=keel-nvidia {{ just_executable() }} build

# Load an already built NVIDIA OCI layout into podman as localhost/keel-nvidia
[group('build')]
export-nvidia:
    BST_FLAGS="${BST_FLAGS:---no-interactive} --option image_variant keel-nvidia" BST_TARGET=oci/keel-nvidia.bst BUILD_IMAGE_NAME=keel-nvidia {{ just_executable() }} export
