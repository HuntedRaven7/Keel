#!/usr/bin/env bash
# Tests for sysext-pack.sh. Uses stubs for scripts/sysext/build.sh and
# verify.sh (PR #29) so it runs with only bash, tar, sha256sum and awk; if the
# real PR #29 packer and its tools are present it also runs one real build.
# Usage: scripts/ci/test-sysext-pack.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# A private copy of the repository so the stubs live next to sysext-pack.sh.
repo="$tmp/repo"
mkdir -p "$repo/scripts/ci" "$repo/scripts/sysext" "$tmp/bin"
cp "$here/sysext-pack.sh" "$repo/scripts/ci/"

cat >"$repo/scripts/sysext/build.sh" <<'EOF'
#!/usr/bin/env bash
# Test stub for PR #29's DDI packer: tar up the tree instead of GPT+EROFS.
set -euo pipefail
tree="" arch="$(uname -m)" output="" name=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --tree) tree=${2:?}; shift 2 ;;
        --arch) arch=${2:?}; shift 2 ;;
        --output) output=${2:?}; shift 2 ;;
        *) name=$1; shift ;;
    esac
done
rel="$tree/usr/lib/extension-release.d/extension-release.$name"
level=$(sed -n 's/^SYSEXT_LEVEL=//p' "$rel" | head -n 1)
mkdir -p "$output"
image="$name-$level-$arch.raw"
tar -cf "$output/$image" -C "$tree" usr
(cd "$output" && sha256sum "$image" > "$image.sha256")
"$(dirname "$0")/verify.sh" --name "$name" --level "$level" --arch "$arch" "$output/$image"
echo "$output/$image"
EOF
chmod +x "$repo/scripts/sysext/build.sh"

cat >"$repo/scripts/sysext/verify.sh" <<'EOF'
#!/usr/bin/env bash
# Test stub for PR #29's verifier: read extension-release from the tar stub.
set -euo pipefail
name="" level="" arch="" image=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --name) name=${2:?}; shift 2 ;;
        --level) level=${2:?}; shift 2 ;;
        --arch) arch=${2:?}; shift 2 ;;
        *) image=$1; shift ;;
    esac
done
echo "stub-verify $name $level $arch" >> "${SYSEXT_PACK_TEST_LOG:-/dev/null}"
rel="usr/lib/extension-release.d/extension-release.$name"
content=$(tar -xOf "$image" "$rel")
grep -qx "SYSEXT_LEVEL=$level" <<<"$content"
case "$arch" in x86_64) want=x86-64 ;; aarch64) want=arm64 ;; esac
if grep -q '^ARCHITECTURE=' <<<"$content"; then
    grep -qx "ARCHITECTURE=$want" <<<"$content"
fi
EOF
chmod +x "$repo/scripts/sysext/verify.sh"

# sysext-pack.sh reads a .raw with systemd-dissect --copy-from; this stub
# implements it on top of the tar images that build.sh makes.
cat >"$tmp/bin/systemd-dissect" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1" = "--copy-from" ]; then
    image=$2; path=$3; dest=$4
    tar -xOf "$image" "${path#/}" > "$dest"
    exit 0
fi
exit 2
EOF
chmod +x "$tmp/bin/systemd-dissect"
pack="$repo/scripts/ci/sysext-pack.sh"
export PATH="$tmp/bin:$PATH"
export SYSEXT_PACK_TEST_LOG="$tmp/verify.log"

mk() { # dir name level [extra line]
    mkdir -p "$1/usr/lib/extension-release.d" "$1/usr/bin"
    { echo "ID=keel"; echo "SYSEXT_ID=$2"; echo "SYSEXT_LEVEL=$3"; echo "SYSEXT_VERSION_ID=1.0"; [[ -z ${4:-} ]] || echo "$4"; } >"$1/usr/lib/extension-release.d/extension-release.$2"
    echo hi >"$1/usr/bin/hello"
}

mk "$tmp/tree" keel-docker 26.08 "ARCHITECTURE=x86-64"
out=$("$pack" keel-docker x86_64 "$tmp/tree" "$tmp/out")
[[ -f $tmp/out/keel-docker-26.08-x86_64.raw ]] && ok "file name carries the level and arch" || bad "file name: $out"
(cd "$tmp/out" && sha256sum -c keel-docker-26.08-x86_64.raw.sha256 >/dev/null) && ok "sha256 file verifies" || bad "sha256"
[[ $(tar -xOf "$tmp/out/keel-docker-26.08-x86_64.raw" usr/bin/hello) == hi ]] && ok "image holds the tree" || bad "image content"
[[ $(awk '{print $2}' "$tmp/out/keel-docker-26.08-x86_64.raw.sha256") == keel-docker-26.08-x86_64.raw ]] && ok ".sha256 names the asset" || bad ".sha256 content"
grep -qx 'stub-verify keel-docker 26.08 x86_64' "$SYSEXT_PACK_TEST_LOG" && ok "verify.sh checked the packed image" || bad "verify.sh not called"

# A ready .raw is used as is, its level and arch are read from inside it, and
# verify.sh validates it.
mkdir -p "$tmp/rawdir"; mk "$tmp/inner" keel-k3s 27.01 "ARCHITECTURE=arm64"
tar -cf "$tmp/rawdir/k3s.raw" -C "$tmp/inner" usr
out=$("$pack" keel-k3s aarch64 "$tmp/rawdir" "$tmp/out")
[[ -f $tmp/out/keel-k3s-27.01-aarch64.raw ]] && ok "prebuilt .raw" || bad "prebuilt .raw: $out"
grep -qx 'stub-verify keel-k3s 27.01 aarch64' "$SYSEXT_PACK_TEST_LOG" && ok "verify.sh checked the .raw input" || bad ".raw not verified"

mk "$tmp/kubeadm" keel-kubeadm 26.08 "ARCHITECTURE=x86-64"
out=$("$pack" keel-kubeadm x86_64 "$tmp/kubeadm" "$tmp/out")
[[ -f $tmp/out/keel-kubeadm-26.08-x86_64.raw && -f $tmp/out/keel-kubeadm-26.08-x86_64.raw.sha256 ]] && ok "keel-kubeadm asset and .sha256" || bad "keel-kubeadm: $out"

# Refusals.
# The release file must be named after the image: extension-release.docker does not fit keel-docker.
mk "$tmp/oldname" docker 26.08
if "$pack" keel-docker x86_64 "$tmp/oldname" "$tmp/o2" >/dev/null 2>&1; then bad "extension-release.docker accepted for keel-docker"; else ok "extension-release name must match the sysext name"; fi
# SYSEXT_LEVEL in the environment, when set, must equal the file's.
if SYSEXT_LEVEL=27.01 "$pack" keel-docker x86_64 "$tmp/tree" "$tmp/o2" >/dev/null 2>&1; then bad "level skew accepted"; else ok "SYSEXT_LEVEL env mismatch refused"; fi
SYSEXT_LEVEL=26.08 "$pack" keel-docker x86_64 "$tmp/tree" "$tmp/o3" >/dev/null && ok "SYSEXT_LEVEL env match accepted" || bad "level match refused"
mk "$tmp/skew" keel-docker 26.08 "ARCHITECTURE=arm64"
if "$pack" keel-docker x86_64 "$tmp/skew" "$tmp/o2" >/dev/null 2>&1; then bad "arch mismatch accepted"; else ok "ARCHITECTURE mismatch refused"; fi
mkdir -p "$tmp/nolevel/usr/lib/extension-release.d"; echo ID=keel >"$tmp/nolevel/usr/lib/extension-release.d/extension-release.keel-docker"
if "$pack" keel-docker x86_64 "$tmp/nolevel" "$tmp/o2" >/dev/null 2>&1; then bad "missing SYSEXT_LEVEL accepted"; else ok "missing SYSEXT_LEVEL refused"; fi
mkdir -p "$tmp/norel/usr"
if "$pack" keel-docker x86_64 "$tmp/norel" "$tmp/o2" >/dev/null 2>&1; then bad "missing release file accepted"; else ok "missing release file refused"; fi
if "$pack" docker x86_64 "$tmp/tree" "$tmp/o2" >/dev/null 2>&1; then bad "unprefixed name accepted"; else ok "unprefixed name refused"; fi
mkdir -p "$tmp/two"; cp "$tmp/rawdir/k3s.raw" "$tmp/two/a.raw"; cp "$tmp/rawdir/k3s.raw" "$tmp/two/b.raw"
if "$pack" keel-k3s aarch64 "$tmp/two" "$tmp/o2" >/dev/null 2>&1; then bad "two .raw inputs accepted"; else ok "more than one .raw refused"; fi

# Without PR #29's packer, root trees must fail with a clear message, while
# a ready .raw still works (verified by verify.sh).
rm "$repo/scripts/sysext/build.sh"
if err=$("$pack" keel-docker x86_64 "$tmp/tree" "$tmp/o2" 2>&1 >/dev/null); then
    bad "root tree packed without PR #29's build.sh"
elif grep -q 'PR #29' <<<"$err"; then
    ok "missing PR #29 packer fails with a clear error"
else
    bad "missing PR #29 packer error: $err"
fi
"$pack" keel-k3s aarch64 "$tmp/rawdir" "$tmp/o4" >/dev/null && ok ".raw still packs without build.sh" || bad ".raw needs build.sh"

# If the real PR #29 packer and its tools are here, check one real DDI too.
real="$here/../sysext/build.sh"
if [[ -f $real ]] && command -v systemd-repart >/dev/null && command -v mkfs.erofs >/dev/null &&
   command -v dump.erofs >/dev/null && command -v veritysetup >/dev/null && command -v sfdisk >/dev/null; then
    mkdir -p "$tmp/real/scripts/ci" "$tmp/real/scripts/sysext"
    cp "$here/sysext-pack.sh" "$tmp/real/scripts/ci/"
    cp "$here/../sysext/build.sh" "$here/../sysext/verify.sh" "$tmp/real/scripts/sysext/"
    cp -R "$here/../sysext/repart.d" "$tmp/real/scripts/sysext/"
    out=$("$tmp/real/scripts/ci/sysext-pack.sh" keel-docker x86_64 "$tmp/tree" "$tmp/real-out")
    [[ -f $tmp/real-out/keel-docker-26.08-x86_64.raw.sha256 ]] &&
        (cd "$tmp/real-out" && sha256sum -c keel-docker-26.08-x86_64.raw.sha256 >/dev/null) &&
        ok "real PR #29 DDI packer" || bad "real PR #29 DDI packer: $out"
else
    echo "SKIP real PR #29 DDI packer test (build.sh or its tools not present)"
fi
exit "$fail"
