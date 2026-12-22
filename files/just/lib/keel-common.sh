#!/usr/bin/env bash
# shellcheck shell=bash
# Shared helpers for Keel ujust recipes. Source this file; do not execute it.

# Release layout (see docs/ujust.md). Change here only.
#   tag:    sysext-<SYSEXT_LEVEL>
#   asset:  <name>-<SYSEXT_LEVEL>-<arch>.raw   (name is keel-docker, keel-k3s, ...)
#   sha256: <asset>.sha256 (i.e. <name>-<level>-<arch>.raw.sha256)   ("<hex>  <asset>")
KEEL_SYSEXT_REPO="${KEEL_SYSEXT_REPO:-https://github.com/HuntedRaven7/Keel/releases}"

# Test seam: every filesystem path is prefixed with KEEL_ROOT (empty on a real host).
KEEL_ROOT="${KEEL_ROOT:-}"

# Allow-list of sysext names this tooling manages.
KEEL_SYSEXT_NAMES=(keel-docker keel-k3s keel-kubeadm keel-tailscale keel-netbird)

# shellcheck disable=SC2016 # backticks are literal text
KEEL_SUDO_MSG='This needs `sudo`! re-run with `sudo !!` or add `sudo` to the command manually.'

info() { printf '%s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

# Map an absolute host path into the (possibly fake) root.
root_path() { printf '%s%s' "${KEEL_ROOT}" "$1"; }

# KEEL_EUID exists so tests can run unprivileged. It can only make a check fail
# later, it cannot grant privileges.
need_root() {
    if [[ "${KEEL_EUID:-${EUID}}" -ne 0 ]]; then
        printf '%s\n' "${KEEL_SUDO_MSG}" >&2
        exit 1
    fi
}

valid_name() {
    local n="$1" x
    for x in "${KEEL_SYSEXT_NAMES[@]}"; do
        [[ "${n}" == "${x}" ]] && return 0
    done
    return 1
}

require_name() {
    valid_name "${1:-}" || die "unknown sysext '${1:-}' (allowed: ${KEEL_SYSEXT_NAMES[*]})"
}

valid_port() {
    local p="${1:-}"
    [[ "${p}" =~ ^[1-9][0-9]{0,4}$ ]] && ((10#${p} <= 65535))
}

valid_proto() { [[ "${1:-}" == tcp || "${1:-}" == udp ]]; }

# valid_user NAME: POSIX-ish login name.
valid_user() { [[ "${1:-}" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; }

# os_release_get KEY [FILE]: print KEY's value without sourcing the file.
os_release_get() {
    local key="$1" file="${2:-$(root_path /etc/os-release)}" line
    [[ -r "${file}" ]] || return 0
    line="$(grep -m1 "^${key}=" "${file}" || true)"
    line="${line#*=}"
    line="${line%\"}"
    line="${line#\"}"
    line="${line%\'}"
    line="${line#\'}"
    printf '%s' "${line}"
}

host_level() {
    local l
    l="$(os_release_get SYSEXT_LEVEL)"
    [[ -n "${l}" ]] || die "/etc/os-release has no SYSEXT_LEVEL; refusing to pick a sysext"
    [[ "${l}" =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected SYSEXT_LEVEL '${l}' in /etc/os-release"
    printf '%s' "${l}"
}

ext_dir() { root_path /var/lib/extensions; }

curl_get() {
    curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
        --retry 3 --output "$2" "$1"
}

file_sha256() { sha256sum -- "$1" | awk '{print $1}'; }

# check_level IMAGE NAME LEVEL: refuse unless the image's extension-release
# SYSEXT_LEVEL equals the host's.
check_level() {
    local img="$1" name="$2" level="$3" tmp got
    tmp="$(mktemp)"
    if ! systemd-dissect --copy-from "${img}" "/usr/lib/extension-release.d/extension-release.${name}" "${tmp}"; then
        rm -f "${tmp}"
        die "cannot read extension-release.${name} from ${img}"
    fi
    got="$(os_release_get SYSEXT_LEVEL "${tmp}")"
    rm -f "${tmp}"
    [[ -n "${got}" ]] || die "${name}: extension-release has no SYSEXT_LEVEL; refusing to merge"
    [[ "${got}" == "${level}" ]] ||
        die "${name}: SYSEXT_LEVEL '${got}' does not match host '${level}'; refusing to merge"
}

sysext_units() {
    case "$1" in
        keel-docker) echo "docker.socket containerd.service" ;;
        keel-k3s) echo "k3s.service" ;;
        keel-kubeadm) echo "keel-containerd.service kubelet.service" ;;
        keel-tailscale) echo "tailscaled.service" ;;
        keel-netbird) echo "netbird.service" ;;
    esac
}

# Units that are enabled but not started. kubelet crash-loops until
# 'kubeadm init' or 'kubeadm join' has run.
sysext_enable_only() { [[ "$1" == keel-kubeadm && "$2" == kubelet.service ]]; }

pre_install() {
    local name="$1" dir other
    dir="$(ext_dir)"
    case "${name}" in
        keel-k3s | keel-kubeadm)
            [[ "${name}" == keel-k3s ]] && other=keel-kubeadm || other=keel-k3s
            [[ ! -e "${dir}/${other}.raw" ]] ||
                die "${other} is installed; k3s and kubeadm do not coexist. Run the kubernetes-remove recipe for ${other} first."
            if [[ -e "${dir}/keel-docker.raw" ]]; then
                warn "DISCLAIMER: the Docker sysext is installed. ${name} coexistence with Docker (containerd sockets, nftables/iptables rules, cgroup driver) is UNTESTED."
            fi
            if [[ -n "$(swapon --noheadings --show 2>/dev/null || true)" ]]; then
                warn "swap is active; kubelet and k3s expect swap to be off."
            fi
            ;;
        keel-docker)
            if [[ -e "${dir}/keel-k3s.raw" || -e "${dir}/keel-kubeadm.raw" ]]; then
                warn "DISCLAIMER: a Kubernetes sysext is installed. Coexistence with Docker is UNTESTED."
            fi
            ;;
    esac
}

post_merge() {
    # Safe to repeat. Failures here are reported, not fatal.
    systemd-sysusers || warn "systemd-sysusers failed"
    systemd-tmpfiles --create || warn "systemd-tmpfiles failed"
    systemctl restart systemd-sysctl.service systemd-modules-load.service ||
        warn "could not reload sysctl/modules-load"
}

add_user_to_docker_group() {
    local user="${SUDO_USER:-}"
    if [[ -z "${user}" || "${user}" == root ]]; then
        warn "no invoking non-root user (SUDO_USER); not adding anyone to the docker group"
        return 0
    fi
    valid_user "${user}" || die "refusing odd SUDO_USER '${user}'"
    getent passwd "${user}" >/dev/null || die "user '${user}' does not exist"
    getent group docker >/dev/null || die "group 'docker' does not exist after merge"
    if id -nG "${user}" | tr ' ' '\n' | grep -qx docker; then
        info "${user} is already in the docker group"
    else
        usermod -aG docker "${user}"
        info "added ${user} to the docker group (log out and in again to apply)"
    fi
}

install_sysext() {
    local name="$1" level arch base asset dir tmp expected sum_asset target u
    require_name "${name}"
    need_root
    level="$(host_level)"
    arch="$(uname -m)"
    [[ "${arch}" =~ ^[A-Za-z0-9_]+$ ]] || die "odd architecture '${arch}'"
    pre_install "${name}"

    base="${KEEL_SYSEXT_REPO}/download/sysext-${level}"
    asset="${name}-${level}-${arch}.raw"
    dir="$(ext_dir)"
    target="${dir}/${name}.raw"
    install -d -m 0755 "${dir}"
    tmp="$(mktemp -d "${dir}/.keel-XXXXXX")"
    # shellcheck disable=SC2064
    trap "rm -rf -- '${tmp}'" EXIT

    info "fetching checksum for ${asset}"
    curl_get "${base}/${asset}.sha256" "${tmp}/sum" || die "could not download ${base}/${asset}.sha256"
    expected="$(awk 'NR==1 {print tolower($1)}' "${tmp}/sum")"
    sum_asset="$(awk 'NR==1 {print $2}' "${tmp}/sum")"
    [[ "${expected}" =~ ^[0-9a-f]{64}$ ]] || die "malformed checksum file for ${asset}"
    # Parity with scripts/ci/sysext-publish.sh: "<hex>  <asset>", never a sum for another asset.
    [[ "${sum_asset}" == "${asset}" ]] ||
        die "checksum file for ${asset} names '${sum_asset}'; refusing to install"

    if [[ -f "${target}" && "$(file_sha256 "${target}")" == "${expected}" ]]; then
        info "${name}.raw is already up to date"
    else
        info "downloading ${asset}"
        curl_get "${base}/${asset}" "${tmp}/${name}.raw" || die "could not download ${base}/${asset}"
        [[ "$(file_sha256 "${tmp}/${name}.raw")" == "${expected}" ]] ||
            die "sha256 mismatch for ${asset}; not installing"
        check_level "${tmp}/${name}.raw" "${name}" "${level}"
        chmod 0644 "${tmp}/${name}.raw"
        mv -f -- "${tmp}/${name}.raw" "${target}"
    fi
    # Also covers a re-run where the file is current but not merged yet.
    check_level "${target}" "${name}" "${level}"

    systemd-sysext refresh
    post_merge
    local start=() idle=()
    for u in $(sysext_units "${name}"); do
        if sysext_enable_only "${name}" "${u}"; then idle+=("${u}"); else start+=("${u}"); fi
    done
    [[ ${#start[@]} -eq 0 ]] || systemctl enable --now "${start[@]}"
    [[ ${#idle[@]} -eq 0 ]] || systemctl enable "${idle[@]}"
    if [[ "${name}" == keel-docker ]]; then
        add_user_to_docker_group
    fi
    u="$(sysext_units "${name}")"
    info "${name} sysext merged; enabled: ${u}"
}

remove_sysext() {
    local name="$1" dir u
    require_name "${name}"
    need_root
    dir="$(ext_dir)"
    # Disable while the unit files still exist.
    for u in $(sysext_units "${name}"); do
        systemctl disable --now "${u}" 2>/dev/null || warn "could not disable ${u} (already gone?)"
    done
    rm -f -- "${dir}/${name}.raw"
    systemd-sysext refresh
    info "${name} sysext removed"
    if [[ "${name}" == keel-docker ]]; then
        info "/var/lib/docker was left in place."
    fi
}
