#!/usr/bin/env bash
# Plain-bash tests for the Keel ujust recipes. Runs the real recipes through
# `just` against a fake root, with stubbed systemctl, systemd-sysext, curl etc.
# Usage: tests/ujust/run.sh
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JUSTFILE="${HERE}/../../files/just/60-custom.just"
SUDO_MSG='This needs `sudo`! re-run with `sudo !!` or add `sudo` to the command manually.'
pass=0
fail=0
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

ok() { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; [[ -z "${2:-}" ]] || printf '     %s\n' "$2"; }

# --- stubs -------------------------------------------------------------------
BIN="${TMP}/bin"
mkdir -p "${BIN}"
for c in systemctl systemd-sysext systemd-sysusers systemd-tmpfiles usermod nft \
    mokutil uupd git loginctl newuidmap dockerd-rootless-setuptool.sh; do
    printf '#!/bin/sh\necho "%s $*" >>"$STUB_LOG"\nexit 0\n' "$c" >"${BIN}/${c}"
done
# git clone creates a fake brew checkout
cat >"${BIN}/git" <<'S'
#!/bin/sh
echo "git $*" >>"$STUB_LOG"
if [ "$1" = clone ]; then
    for last; do :; done
    mkdir -p "$last/bin"
    printf '#!/bin/sh\n' >"$last/bin/brew"
    chmod +x "$last/bin/brew"
fi
S
cat >"${BIN}/swapon" <<'S'
#!/bin/sh
exit 0
S
cat >"${BIN}/mokutil" <<'S'
#!/bin/sh
echo "mokutil $*" >>"$STUB_LOG"
case "$1" in
    --sb-state) echo "${STUB_SB:-SecureBoot enabled}" ;;
    --test-key) echo "${STUB_KEY:-is not enrolled}" ;;
esac
exit 0
S
cat >"${BIN}/getent" <<'S'
#!/bin/sh
exit 0
S
cat >"${BIN}/id" <<'S'
#!/bin/sh
case "$1" in
    -nG) echo "${STUB_GROUPS:-quinn wheel}" ;;
    -gn) echo quinn ;;
    -un) echo quinn ;;
esac
S
cat >"${BIN}/chown" <<'S'
#!/bin/sh
echo "chown $*" >>"$STUB_LOG"
S
cat >"${BIN}/curl" <<'S'
#!/bin/sh
echo "curl $*" >>"$STUB_LOG"
out=""
while [ $# -gt 0 ]; do
    case "$1" in
        --output) out="$2"; shift ;;
        http*) url="$1" ;;
    esac
    shift
done
f="$STUB_SERVE/$(basename "$url")"
[ -f "$f" ] || { echo "curl: 404 $url" >&2; exit 22; }
cp "$f" "$out"
S
cat >"${BIN}/systemd-dissect" <<'S'
#!/bin/sh
echo "systemd-dissect $*" >>"$STUB_LOG"
# --copy-from IMAGE SRC DEST ; image content is the "payload" the test serves
cp "$STUB_EXT_RELEASE" "$4"
S
chmod +x "${BIN}"/*

# --- fixtures ----------------------------------------------------------------
LEVEL="26.08"
ARCH="$(uname -m)"

new_env() {
    ROOT="${TMP}/root.$1"
    SERVE="${TMP}/serve.$1"
    export STUB_LOG="${TMP}/log.$1"
    export STUB_SERVE="${SERVE}"
    export STUB_EXT_RELEASE="${TMP}/extrel.$1"
    rm -rf "${ROOT}" "${SERVE}"
    mkdir -p "${ROOT}/etc" "${ROOT}/var/lib/extensions" "${SERVE}"
    : >"${STUB_LOG}"
    printf 'ID=keel\nVERSION_ID=1\nSYSEXT_LEVEL=%s\n' "${LEVEL}" >"${ROOT}/etc/os-release"
    printf 'ID=_any\nSYSEXT_LEVEL=%s\n' "${LEVEL}" >"${STUB_EXT_RELEASE}"
}

serve_sysext() { # name [level]
    local name="$1" lvl="${2:-${LEVEL}}" asset
    asset="${name}-${LEVEL}-${ARCH}.raw"
    printf 'payload %s %s\n' "${name}" "${lvl}" >"${SERVE}/${asset}"
    (cd "${SERVE}" && sha256sum "${asset}" >"${asset}.sha256")
}

# run NAME [VAR=val ...] -- recipe args...   (stdout+stderr in $OUT, status in $RC)
run() {
    shift
    local envs=()
    while [[ "$1" != -- ]]; do envs+=("$1"); shift; done
    shift
    OUT="$(env PATH="${BIN}:${PATH}" KEEL_ROOT="${ROOT}" KEEL_EUID=0 SUDO_USER=quinn \
        "${envs[@]}" just --justfile "${JUSTFILE}" "$@" 2>&1)"
    RC=$?
}

expect_rc() { [[ "${RC}" -eq "$1" ]] && ok "$2" || bad "$2" "rc=${RC} out=${OUT}"; }
expect_out() { [[ "${OUT}" == *"$1"* ]] && ok "$2" || bad "$2" "missing '$1' in: ${OUT}"; }
expect_log() { grep -qF -- "$1" "${STUB_LOG}" && ok "$2" || bad "$2" "log lacks '$1': $(cat "${STUB_LOG}")"; }
expect_nolog() { grep -qF -- "$1" "${STUB_LOG}" && bad "$2" "log has '$1'" || ok "$2"; }

# --- sudo message ------------------------------------------------------------
for r in docker docker-remove "kubernetes k3s" tailscale netbird-remove "open-port 22" "close-port 22" brew update; do
    new_env sudo
    serve_sysext docker
    # shellcheck disable=SC2086
    run sudo KEEL_EUID=1000 -- ${r}
    if [[ "${RC}" -ne 0 && "${OUT}" == *"${SUDO_MSG}"* ]]; then ok "sudo message: ${r}"; else bad "sudo message: ${r}" "rc=${RC} out=${OUT}"; fi
done
new_env sudo
run sudo KEEL_EUID=1000 -- nvidia-mok
[[ "${OUT}" == *"${SUDO_MSG}"* ]] && ok "sudo message: nvidia-mok" || bad "sudo message: nvidia-mok" "${OUT}"

# --- ports -------------------------------------------------------------------
for p in 0 65536 99999 abc -1 "1;rm" "01" "" "22 "; do
    new_env port
    run port -- open-port "$p"
    [[ "${RC}" -ne 0 && ! -e "${ROOT}/etc/nftables.d" ]] && ok "invalid port rejected: '${p}'" || bad "invalid port rejected: '${p}'" "rc=${RC} ${OUT}"
done
new_env port
run port -- open-port 22 icmp
expect_rc 1 "invalid protocol rejected"
run port -- open-port 8080 udp
expect_rc 0 "open udp/8080"
[[ -f "${ROOT}/etc/nftables.d/keel-port-udp-8080.nft" ]] && ok "port file written" || bad "port file written"
grep -q 'udp dport 8080 accept' "${ROOT}/etc/nftables.d/keel-port-udp-8080.nft" && ok "port rule content" || bad "port rule content"
run port -- open-port 8080 udp
expect_rc 0 "open-port re-run"
[[ "$(find "${ROOT}/etc/nftables.d" -type f | wc -l)" -eq 1 ]] && ok "re-run leaves one file" || bad "re-run leaves one file"
expect_log "systemctl reload-or-restart nftables.service" "nftables reloaded"
run port -- open-port 65535
expect_rc 0 "port 65535 accepted"
run port -- close-port 8080 udp
expect_rc 0 "close-port"
[[ ! -e "${ROOT}/etc/nftables.d/keel-port-udp-8080.nft" ]] && ok "port file removed" || bad "port file removed"
run port -- close-port 8080 udp
expect_rc 0 "close-port re-run"
# rejected by nft: reverted
printf '#!/bin/sh\nexit 1\n' >"${BIN}/nft"
printf 'include "/etc/nftables.d/*.nft"\n' >"${ROOT}/etc/nftables.conf"
run port -- open-port 9999
[[ "${RC}" -ne 0 && ! -e "${ROOT}/etc/nftables.d/keel-port-tcp-9999.nft" ]] && ok "nft rejection reverts" || bad "nft rejection reverts" "${OUT}"
printf '#!/bin/sh\necho "nft $*" >>"$STUB_LOG"\n' >"${BIN}/nft"

# --- docker ------------------------------------------------------------------
new_env docker
serve_sysext docker
run docker -- docker
expect_rc 0 "docker install"
[[ -f "${ROOT}/var/lib/extensions/docker.raw" ]] && ok "docker.raw installed" || bad "docker.raw installed"
expect_log "systemd-sysext refresh" "sysext refresh called"
expect_log "systemctl enable --now docker.socket containerd.service" "units enabled"
expect_log "usermod -aG docker quinn" "user added to docker group"
expect_log "releases/download/sysext-${LEVEL}/docker-${LEVEL}-${ARCH}.raw" "download URL uses repo and scheme"
: >"${STUB_LOG}"
run docker -- docker
expect_rc 0 "docker re-run"
expect_nolog "docker-${LEVEL}-${ARCH}.raw " "re-run skips download of image"
run docker -- docker-remove
: >"${STUB_LOG}"
serve_sysext docker
run docker STUB_GROUPS="quinn docker" -- docker
expect_nolog "usermod" "no usermod when already in group"
mkdir -p "${ROOT}/var/lib/docker"
run docker -- docker-remove
expect_rc 0 "docker-remove"
[[ ! -e "${ROOT}/var/lib/extensions/docker.raw" && -d "${ROOT}/var/lib/docker" ]] && ok "raw removed, /var/lib/docker kept" || bad "raw removed, /var/lib/docker kept"
run docker -- docker-remove
expect_rc 0 "docker-remove re-run"

# --- checksum / level --------------------------------------------------------
new_env bad
serve_sysext docker
echo tampered >"${SERVE}/docker-${LEVEL}-${ARCH}.raw"
run bad -- docker
[[ "${RC}" -ne 0 && "${OUT}" == *"sha256 mismatch"* && ! -e "${ROOT}/var/lib/extensions/docker.raw" ]] && ok "sha256 mismatch refused" || bad "sha256 mismatch refused" "${OUT}"
new_env lvl
serve_sysext docker
printf 'ID=_any\nSYSEXT_LEVEL=25.01\n' >"${STUB_EXT_RELEASE}"
run lvl -- docker
[[ "${RC}" -ne 0 && "${OUT}" == *"does not match host"* && ! -e "${ROOT}/var/lib/extensions/docker.raw" ]] && ok "SYSEXT_LEVEL mismatch refused" || bad "SYSEXT_LEVEL mismatch refused" "${OUT}"
expect_nolog "systemd-sysext refresh" "no refresh after level mismatch"
printf 'ID=_any\n' >"${STUB_EXT_RELEASE}"
run lvl -- docker
[[ "${RC}" -ne 0 ]] && ok "missing SYSEXT_LEVEL refused" || bad "missing SYSEXT_LEVEL refused"
new_env nolvl
serve_sysext docker
printf 'ID=keel\n' >"${ROOT}/etc/os-release"
run nolvl -- docker
[[ "${RC}" -ne 0 && "${OUT}" == *"no SYSEXT_LEVEL"* ]] && ok "host without SYSEXT_LEVEL refused" || bad "host without SYSEXT_LEVEL refused" "${OUT}"
new_env missing
run missing -- tailscale
expect_rc 1 "missing release asset fails"

# --- kubernetes --------------------------------------------------------------
new_env k8s
serve_sysext k3s
serve_sysext kubeadm
run k8s -- kubernetes nope
expect_rc 1 "kubernetes rejects unknown flavor"
run k8s -- kubernetes k3s
expect_rc 0 "k3s install"
expect_log "systemctl enable --now k3s.service" "k3s enabled and started"
run k8s -- kubernetes kubeadm
[[ "${RC}" -ne 0 && "${OUT}" == *"do not coexist"* ]] && ok "kubeadm refused while k3s installed" || bad "kubeadm refused while k3s installed" "${OUT}"
run k8s -- kubernetes-remove k3s
expect_rc 0 "k3s remove"
serve_sysext docker
run k8s -- docker
run k8s -- kubernetes kubeadm
expect_rc 0 "kubeadm install"
expect_out "DISCLAIMER" "docker coexistence disclaimer printed"
expect_log "systemctl enable kubelet.service" "kubelet enabled only"
run k8s -- kubernetes-remove
expect_rc 0 "kubernetes-remove all"
[[ ! -e "${ROOT}/var/lib/extensions/kubeadm.raw" ]] && ok "kubeadm removed" || bad "kubeadm removed"

# --- tailscale / netbird -----------------------------------------------------
new_env ts
serve_sysext tailscale
serve_sysext netbird
run ts -- tailscale
expect_rc 0 "tailscale install"
expect_log "tailscaled.service" "tailscaled enabled"
run ts -- tailscale-remove
expect_rc 0 "tailscale-remove"
run ts -- netbird
expect_rc 0 "netbird install"
run ts -- netbird-remove
expect_rc 0 "netbird-remove"
run ts -- netbird-remove
expect_rc 0 "netbird-remove re-run"

# --- nvidia-mok --------------------------------------------------------------
new_env mok
run mok -- nvidia-mok /etc/pki/missing.der
expect_rc 1 "nvidia-mok missing cert"
mkdir -p "${ROOT}/etc/pki"
echo x >"${ROOT}/etc/pki/k.der"
run mok -- nvidia-mok /etc/pki/k.der
expect_rc 0 "nvidia-mok import"
expect_log "mokutil --import" "mokutil --import called"
: >"${STUB_LOG}"
run mok STUB_KEY="is already enrolled" -- nvidia-mok /etc/pki/k.der
expect_nolog "--import" "nvidia-mok skips when enrolled"
run mok STUB_SB="SecureBoot disabled" -- nvidia-mok /etc/pki/k.der
expect_nolog "--import" "nvidia-mok skips when Secure Boot off"
run mok -- nvidia-mok '../../etc/passwd'
expect_rc 1 "nvidia-mok rejects traversal"

# --- brew --------------------------------------------------------------------
new_env brew
run brew -- brew
expect_rc 0 "brew install"
[[ -x "${ROOT}/home/linuxbrew/.linuxbrew/bin/brew" ]] && ok "brew binary present" || bad "brew binary present"
: >"${STUB_LOG}"
run brew -- brew
expect_nolog "git clone" "brew re-run does not clone"

# --- update / status ---------------------------------------------------------
new_env upd
serve_sysext docker
run upd -- docker
: >"${STUB_LOG}"
run upd -- update
expect_rc 0 "update"
expect_log "uupd" "uupd run"
expect_log "systemd-sysext refresh" "installed sysext refreshed"
run upd KEEL_EUID=1000 -- sysext-status
expect_rc 0 "sysext-status works without root"
expect_out "host SYSEXT_LEVEL: ${LEVEL}" "status shows level"
expect_out "docker:" "status lists docker"

printf '\n%d passed, %d failed\n' "${pass}" "${fail}"
[[ "${fail}" -eq 0 ]]
