#!/usr/bin/env bash
# Fetch Homebrew on demand into /home/linuxbrew/.linuxbrew, owned by the invoking user.
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

# Pinned Homebrew/brew release tag. Bump this line (Renovate or by hand) to update.
# Looked up 2026-12-22 with: gh api repos/Homebrew/brew/releases/latest --jq .tag_name
# renovate: datasource=github-releases depName=Homebrew/brew
KEEL_BREW_TAG="7.0.22"

prefix="$(root_path /home/linuxbrew/.linuxbrew)"
seed="$(root_path /usr/share/bluefin/homebrew-seed)"
BREW_GIT_URL="${KEEL_BREW_GIT_URL:-https://github.com/Homebrew/brew}"

if [[ -x "${prefix}/bin/brew" ]]; then
    info "Homebrew is already installed at /home/linuxbrew/.linuxbrew"
    exit 0
fi

need_root
user="${SUDO_USER:-}"
[[ -n "${user}" && "${user}" != root ]] || die "run via sudo from the user that will own Homebrew"
valid_user "${user}" || die "refusing odd SUDO_USER '${user}'"
getent passwd "${user}" >/dev/null || die "user '${user}' does not exist"

install -d -m 0755 "${prefix}"
if [[ -d "${seed}/Homebrew" ]]; then
    info "using the Homebrew seed shipped in the image"
    cp -a "${seed}/." "${prefix}/"
else
    info "cloning Homebrew ${KEEL_BREW_TAG} from ${BREW_GIT_URL}"
    # A previous interrupted run may leave a partial clone behind.
    rm -rf -- "${prefix}/Homebrew"
    git clone --quiet --depth 1 --branch "${KEEL_BREW_TAG}" "${BREW_GIT_URL}" "${prefix}/Homebrew"
    install -d "${prefix}/bin"
    ln -sfn ../Homebrew/bin/brew "${prefix}/bin/brew"
fi
group="$(id -gn "${user}")"
chown -R "${user}:${group}" "$(root_path /home/linuxbrew)"
[[ -x "${prefix}/bin/brew" ]] || die "Homebrew install incomplete: ${prefix}/bin/brew missing"
info "Homebrew installed. Add it to your shell:"
info "  eval \"\$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)\""
