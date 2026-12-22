#!/usr/bin/env bash
# Usage: keel-port.sh open|close PORT [tcp|udp]
# Manages /etc/nftables.d/keel-port-<proto>-<port>.nft, pulled in by the main ruleset.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

action="${1:-}"
port="${2:-}"
proto="${3:-tcp}"

[[ "${action}" == open || "${action}" == close ]] || die "usage: keel-port.sh open|close PORT [tcp|udp]"
valid_port "${port}" || die "invalid port '${port}' (1-65535)"
valid_proto "${proto}" || die "invalid protocol '${proto}' (tcp or udp)"

# PROPOSED: the firewall ruleset is tracked in #9; adjust when it lands.
fam="${KEEL_NFT_FAMILY:-inet}"
table="${KEEL_NFT_TABLE:-filter}"
chain="${KEEL_NFT_CHAIN:-input}"
for v in "${fam}" "${table}" "${chain}"; do
    [[ "${v}" =~ ^[a-z][a-z0-9_]*$ ]] || die "invalid nftables name '${v}'"
done

need_root

dir="$(root_path /etc/nftables.d)"
conf="$(root_path "${KEEL_NFT_CONF:-/etc/nftables.conf}")"
file="${dir}/keel-port-${proto}-${port}.nft"
backup=""

if [[ -f "${conf}" ]] && ! grep -q 'nftables\.d' "${conf}"; then
    warn "${conf#"${KEEL_ROOT}"} does not include /etc/nftables.d/*.nft; the rule will not load until it does"
fi

restore() {
    if [[ -n "${backup}" ]]; then
        mv -f -- "${backup}" "${file}"
    else
        rm -f -- "${file}"
    fi
}

if [[ "${action}" == open ]]; then
    install -d -m 0755 "${dir}"
    if [[ -e "${file}" ]]; then
        backup="$(mktemp "${dir}/.keel-backup-XXXXXX")"
        cp -p -- "${file}" "${backup}"
    fi
    printf '# Managed by ujust open-port. Remove with ujust close-port.\nadd rule %s %s %s %s dport %s accept comment "keel-open-port"\n' \
        "${fam}" "${table}" "${chain}" "${proto}" "${port}" >"${file}.tmp"
    mv -f -- "${file}.tmp" "${file}"
    if [[ -f "${conf}" ]] && ! nft --check --file "${conf}"; then
        restore
        die "nftables rejected the new rule; reverted"
    fi
    [[ -z "${backup}" ]] || rm -f -- "${backup}"
    systemctl reload-or-restart nftables.service
    info "opened ${proto}/${port}"
else
    if [[ -e "${file}" ]]; then
        rm -f -- "${file}"
        info "removed ${file#"${KEEL_ROOT}"}"
    else
        info "${proto}/${port} was not opened by ujust; nothing to remove"
    fi
    systemctl reload-or-restart nftables.service
    info "closed ${proto}/${port}"
fi
