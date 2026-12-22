#!/usr/bin/env bash
# Sign kernel modules with the Keel NVIDIA module signing key.
# Runs in elements/nvidia/signed-modules.bst, which stages files/nvidia/signing
# as its source, so the key and the certificate are in the build directory.
#
# Usage: sign-modules.sh <modules-root>
set -euo pipefail

key=private/keel-nvidia-signing.key
cert=keel-nvidia-signing.crt
root="${1:?usage: sign-modules.sh <modules-root>}"

if [[ ! -s "${key}" ]]; then
    echo "FATAL: no signing key at files/nvidia/signing/${key}." >&2
    echo "CI writes it from the secret KEEL_NVIDIA_SIGNING_KEY; for a local build run files/nvidia/signing/keygen.sh --local (docs/nvidia.md)." >&2
    exit 1
fi
if [[ ! -s "${cert}" ]]; then
    echo "FATAL: no certificate at files/nvidia/signing/${cert}; run keygen.sh and commit it (docs/nvidia.md)." >&2
    exit 1
fi

# A key that does not match the certificate that the image ships for MOK
# enrollment gives modules the user's firmware would reject.
if [[ "$(openssl pkey -in "${key}" -pubout)" != "$(openssl x509 -in "${cert}" -pubkey -noout)" ]]; then
    echo "FATAL: ${key} does not match ${cert}" >&2
    exit 1
fi
openssl x509 -in "${cert}" -outform DER -out signing-cert.der

# The kernel's MODULE_SIG_HASH is sha512 (freedesktop-sdk fdsdk-config.sh).
count=0
while IFS= read -r -d '' mod; do
    ko="${mod%.zst}"
    if [[ "${ko}" != "${mod}" ]]; then
        zstd -d -q --rm "${mod}"
    fi
    sign-file sha512 "${key}" signing-cert.der "${ko}"
    if [[ "${ko}" != "${mod}" ]]; then
        # Level 19 is what the kernel elements use (ZSTD_CLEVEL=19).
        zstd -19 -T0 -q --rm "${ko}"
    fi
    count=$((count + 1))
done < <(find "${root}" -type f \( -name '*.ko' -o -name '*.ko.zst' \) -print0)

if [[ "${count}" -eq 0 ]]; then
    echo "FATAL: no kernel modules found under ${root}" >&2
    exit 1
fi

# Every module must now name the certificate as its signer.
signer="$(openssl x509 -in "${cert}" -noout -subject -nameopt multiline | sed -n 's/^ *commonName *= *//p')"
[[ -n "${signer}" ]] || { echo "FATAL: certificate has no commonName" >&2; exit 1; }
bad=0
while IFS= read -r -d '' mod; do
    if [[ "$(modinfo -F signer "${mod}")" != "${signer}" ]]; then
        echo "FATAL: ${mod} is not signed by ${signer}" >&2
        bad=1
    fi
done < <(find "${root}" -type f \( -name '*.ko' -o -name '*.ko.zst' \) -print0)
[[ "${bad}" -eq 0 ]] || exit 1
echo "Signed ${count} kernel modules as: ${signer}"
