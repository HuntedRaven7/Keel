#!/usr/bin/env bash
# Create the Keel NVIDIA module signing key and certificate.
#
#   keygen.sh            Write the certificate (public, commit it) to
#                        keel-nvidia-signing.crt and the private key to
#                        private/keel-nvidia-signing.key (never commit it;
#                        store it as the CI secret KEEL_NVIDIA_SIGNING_KEY).
#   keygen.sh --local    Same, for a local test build only. Never enroll a
#                        --local certificate on a machine you care about, and
#                        never commit it.
#
# Refuses to overwrite an existing key. See docs/nvidia.md, "Secure Boot".
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
key="${here}/private/keel-nvidia-signing.key"
crt="${here}/keel-nvidia-signing.crt"

case "${1:-}" in
    '' | --local) ;;
    *)
        echo "usage: keygen.sh [--local]" >&2
        exit 2
        ;;
esac
if [[ -e "${key}" || -e "${crt}" ]]; then
    echo "keygen.sh: ${key} or ${crt} exists; remove both on purpose to replace them" >&2
    exit 1
fi

subject="/O=Keel/CN=Keel NVIDIA Module Signing Key"
[[ "${1:-}" != --local ]] || subject="/O=Keel/CN=Keel NVIDIA Module Signing Key (LOCAL TEST ONLY)"

umask 077
mkdir -p "${here}/private"
# Same extensions as kmodgenca (akmods): digital signature, code signing, and
# the module-signing purpose OID that Fedora's shim and kernel look for.
openssl req -new -x509 -newkey rsa:4096 -sha512 -days 36500 -nodes \
    -subj "${subject}" \
    -addext "basicConstraints=critical,CA:FALSE" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=codeSigning,1.3.6.1.4.1.2312.16.1.2" \
    -addext "subjectKeyIdentifier=hash" \
    -keyout "${key}" -out "${crt}"
chmod 0644 "${crt}"
echo "certificate: ${crt}"
echo "private key: ${key}"
openssl x509 -in "${crt}" -noout -subject -fingerprint -sha256
