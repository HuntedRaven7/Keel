#!/usr/bin/env bash
# Usage: keel-port.sh open|close PORT [tcp|udp]
# Manages /etc/nftables.d/keel-port-<proto>-<port>.nft (one "add element inet keel
# extra_<proto>_ports" line), pulled in by the include at the end of keel.nft.
# Closing deletes the file; the reload re-creates table inet keel without it.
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

# Layout defined by PR #24 (files/network/keel.nft, keel-nftables.service):
# table "inet keel", sets extra_tcp_ports / extra_udp_ports, ruleset
# /usr/lib/keel/nftables.nft, which ends with include "/etc/nftables.d/*.nft".
ruleset="${KEEL_NFT_RULESET:-/usr/lib/keel/nftables.nft}"
unit="keel-nftables.service"
set_name="extra_${proto}_ports"

need_root

dir="$(root_path /etc/nftables.d)"
conf="$(root_path "${ruleset}")"
file="${dir}/keel-port-${proto}-${port}.nft"
backup=""

if [[ -f "${conf}" ]] && ! grep -q 'nftables\.d' "${conf}"; then
    warn "${ruleset} does not include /etc/nftables.d/*.nft; the port will not open until it does"
fi

restore() {
    if [[ -n "${backup}" ]]; then
        mv -f -- "${backup}" "${file}"
        backup=""
    else
        rm -f -- "${file}"
    fi
}

reload_unit() {
    if ! systemctl reload-or-restart "${unit}"; then
        restore
        die "could not reload ${unit}; reverted"
    fi
}

cleanup_backups() {
    local b
    [[ -z "${backup}" ]] || { rm -f -- "${backup}"; backup=""; }
    for b in "${dir}"/.keel-backup-*; do
        [[ -e "${b}" ]] || continue
        rm -f -- "${b}"
    done
}

if [[ "${action}" == open ]]; then
    install -d -m 0755 "${dir}"
    if [[ -e "${file}" ]]; then
        backup="$(mktemp "${dir}/.keel-backup-XXXXXX")"
        cp -p -- "${file}" "${backup}"
    fi
    printf '# Managed by ujust open-port. Remove with ujust close-port.\nadd element inet keel %s { %s }\n' \
        "${set_name}" "${port}" >"${file}.tmp"
    mv -f -- "${file}.tmp" "${file}"
    if [[ -f "${conf}" ]] && ! nft --check --file "${conf}"; then
        restore
        die "nftables rejected the new rule; reverted"
    fi
    reload_unit
    cleanup_backups
    info "opened ${proto}/${port}"
else
    if [[ -e "${file}" ]]; then
        backup="$(mktemp "${dir}/.keel-backup-XXXXXX")"
        cp -p -- "${file}" "${backup}"
        rm -f -- "${file}"
        info "removed ${file#"${KEEL_ROOT}"}"
    else
        info "${proto}/${port} was not opened by ujust; nothing to remove"
    fi
    reload_unit
    cleanup_backups
    info "closed ${proto}/${port}"
fi
