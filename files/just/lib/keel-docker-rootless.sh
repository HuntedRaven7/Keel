#!/usr/bin/env bash
# Set up rootless Docker for the invoking user. Needs the Docker sysext.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

[[ -e "$(ext_dir)/keel-docker.raw" ]] || die "the Docker sysext is not installed; run the docker recipe first"

user="${SUDO_USER:-}"
if [[ "${KEEL_EUID:-${EUID}}" -ne 0 ]]; then
    user="$(id -un)"
fi
[[ -n "${user}" && "${user}" != root ]] || die "run this as a normal user, or via sudo from one"
valid_user "${user}" || die "refusing odd user name '${user}'"

has_range() { grep -q "^${user}:" "$(root_path "/etc/$1")" 2>/dev/null; }

if ! has_range subuid || ! has_range subgid; then
    need_root
    info "allocating subuid/subgid ranges for ${user}"
    has_range subuid || usermod --add-subuids 100000-165535 "${user}"
    has_range subgid || usermod --add-subgids 100000-165535 "${user}"
fi

if [[ "${KEEL_EUID:-${EUID}}" -eq 0 ]]; then
    info "subuid/subgid are ready. Now run the docker-rootless recipe again as ${user}, without sudo."
    exit 0
fi

command -v newuidmap >/dev/null || die "newuidmap is missing (uidmap tools are required)"
tool=""
for c in dockerd-rootless-setuptool.sh /usr/bin/dockerd-rootless-setuptool.sh /usr/libexec/docker/dockerd-rootless-setuptool.sh; do
    if command -v "${c}" >/dev/null 2>&1; then
        tool="${c}"
        break
    fi
done
[[ -n "${tool}" ]] || die "dockerd-rootless-setuptool.sh not found in the Docker sysext"

loginctl enable-linger "${user}" || warn "could not enable lingering; the rootless daemon will stop when you log out"
"${tool}" install
info "rootless Docker installed. Use: export DOCKER_HOST=unix://\$XDG_RUNTIME_DIR/docker.sock"
info "DISCLAIMER: running rootful and rootless Docker side by side is supported by Docker, but is untested on Keel."
