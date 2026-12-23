#!/usr/bin/env bash
# Inspect a Keel sysext: a built image (keel-<name>-<level>-<arch>.raw) or a
# checked-out artifact tree, and check what `systemd-sysext` and the `ujust`
# recipes (files/just/lib/keel-common.sh, check_level) rely on.
#
# Usage: verify.sh [--name NAME] [--level LEVEL] [--arch x86_64|aarch64]
#                  [--id OS_ID] IMAGE|TREE
#
# NAME, LEVEL and ARCH default to the file name of an image. For a tree, give
# at least --name (or the tree must hold exactly one extension-release file).
# Needs nothing privileged for the supported image type (GPT with an EROFS
# root partition, as scripts/sysext/build.sh makes): partitions are read with
# sfdisk, files with dump.erofs (erofs-utils) and the dm-verity hash with
# veritysetup, when these exist. Without dump.erofs it falls back to
# `systemd-dissect --copy-from`, which needs root, and skips the unit checks.
#
# Checks:
#   - NAME starts with keel- (systemd-sysext matches extension-release.<name> to
#     the image file name, so the prefix is part of the name).
#   - extension-release.<name> exists, has ID, SYSEXT_LEVEL, SYSEXT_ID,
#     SYSEXT_VERSION_ID and ARCHITECTURE, and they match NAME, LEVEL, ARCH,
#     and the host ID (default keel).
#   - the content is below usr/ (and opt/) only.
#   - every system or user unit with an [Install] section is disabled by a
#     preset file shipped in the image, and nothing is enabled by .wants links.
#   - no newuidmap/newgidmap in the image: the base image owns them and gives
#     them file capabilities (elements/keel/capabilities.bst). Rootless Docker
#     needs those; on a host, `just check-caps` checks the image.
#   - image: sha256 file next to it (if any) matches, dm-verity hash verifies.
# Exit status is 0 when every check passed.
set -euo pipefail

name=""
level=""
arch=""
host_id="keel"
target=""

usage() {
    sed -n '2,/^set -euo/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --name) name="${2:?--name needs a value}"; shift 2 ;;
        --level) level="${2:?--level needs a value}"; shift 2 ;;
        --arch) arch="${2:?--arch needs a value}"; shift 2 ;;
        --id) host_id="${2:?--id needs a value}"; shift 2 ;;
        -h | --help) usage; exit 0 ;;
        -*) echo "verify.sh: unknown option '$1'" >&2; exit 2 ;;
        *)
            [[ -z "${target}" ]] || { echo "verify.sh: one image or tree only" >&2; exit 2; }
            target="$1"; shift ;;
    esac
done
[[ -n "${target}" ]] || { usage >&2; exit 2; }
[[ -e "${target}" ]] || { echo "verify.sh: ${target}: no such file or directory" >&2; exit 2; }

fails=0
ok() { printf 'ok:   %s\n' "$*"; }
warn() { printf 'warn: %s\n' "$*" >&2; }
fail() { printf 'FAIL: %s\n' "$*" >&2; fails=$((fails + 1)); }

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

mode=tree
offset=0
if [[ -f "${target}" ]]; then
    mode=image
    base="$(basename -- "${target}")"
    if [[ "${base}" =~ ^(keel-[a-z0-9]+(-[a-z0-9]+)*)-([A-Za-z0-9._]+)-(x86_64|aarch64)\.raw$ ]]; then
        : "${name:=${BASH_REMATCH[1]}}"
        : "${level:=${BASH_REMATCH[3]}}"
        : "${arch:=${BASH_REMATCH[4]}}"
    else
        fail "file name '${base}' is not keel-<name>-<level>-<arch>.raw"
    fi
fi

# ── file access, for a tree or an image ───────────────────────────────────

# Partition table of an image: lines "<index> <start-sector> <size-sectors> <type-guid> <uuid>"
parts() {
    sfdisk -d -- "${target}" 2>/dev/null | awk '
        /^[^ ]+ *: *start=/ {
            idx = $1; sub(/^.*[^0-9]/, "", idx)
            line = $0
            gsub(/[,=:]/, " ", line)
            n = split(line, f, " ")
            start = size = type = uuid = ""
            for (i = 1; i <= n; i++) {
                if (f[i] == "start") start = f[i + 1]
                if (f[i] == "size") size = f[i + 1]
                if (f[i] == "type") type = f[i + 1]
                if (f[i] == "uuid") uuid = f[i + 1]
            }
            print idx, start, size, type, uuid
        }'
}

root_guid_re='^(4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709|B921B045-1DF0-41C3-AF44-4C6F280D3FAE)$'
verity_guid_re='^(2C7357ED-EBD2-46D9-AEC1-23D437EC2BF5|DF3300CE-D69F-4C92-978C-9BFB0F38D820)$'

have_erofs=0
if [[ "${mode}" == image ]]; then
    if command -v dump.erofs >/dev/null 2>&1 && command -v sfdisk >/dev/null 2>&1; then
        while read -r _ start _ type _; do
            if [[ "${type^^}" =~ ${root_guid_re} ]]; then
                offset=$((start * 512))
                have_erofs=1
                break
            fi
        done < <(parts)
        [[ "${have_erofs}" -eq 1 ]] || warn "no root partition found by sfdisk"
    fi
fi

# get_file PATH: print a file's content, return 1 if it does not exist.
get_file() {
    local p="$1"
    if [[ "${mode}" == tree ]]; then
        [[ -f "${target}${p}" ]] && cat -- "${target}${p}"
    elif [[ "${have_erofs}" -eq 1 ]]; then
        dump.erofs --cat --path="${p}" --offset="${offset}" "${target}" 2>/dev/null &&
            return 0
        return 1
    else
        systemd-dissect --copy-from "${target}" "${p}" "${tmp}/f" 2>/dev/null &&
            cat -- "${tmp}/f"
    fi
}

# list_dir PATH: names in a directory, one per line; return 1 if absent.
list_dir() {
    local p="$1"
    if [[ "${mode}" == tree ]]; then
        [[ -d "${target}${p}" ]] || return 1
        ls -1A -- "${target}${p}"
    elif [[ "${have_erofs}" -eq 1 ]]; then
        local out
        out="$(dump.erofs --ls --path="${p}" --offset="${offset}" "${target}" 2>/dev/null)" || return 1
        awk '/NID +TYPE +FILENAME/ { f = 1; next } f && $3 != "." && $3 != ".." { print $3 }' <<<"${out}"
    else
        return 1
    fi
}

can_list=0
if [[ "${mode}" == tree || "${have_erofs}" -eq 1 ]]; then
    can_list=1
fi

# ── extension-release ─────────────────────────────────────────────────────

relname="${name}"
if [[ -z "${relname}" && "${can_list}" -eq 1 ]]; then
    mapfile -t found < <(list_dir /usr/lib/extension-release.d | sed -n 's/^extension-release\.//p')
    if [[ "${#found[@]}" -eq 1 ]]; then
        relname="${found[0]}"
        name="${relname}"
    fi
fi
[[ -n "${relname}" ]] || { echo "verify.sh: cannot tell the extension name; pass --name" >&2; exit 2; }

if [[ ! "${relname}" =~ ^keel-[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
    echo "verify.sh: extension name '${relname}' must be keel-<name>" >&2
    exit 2
fi

relfile="/usr/lib/extension-release.d/extension-release.${relname}"
if ! get_file "${relfile}" >"${tmp}/release"; then
    fail "${relfile} is missing"
    echo "verify.sh: ${fails} check(s) failed" >&2
    exit 1
fi
ok "${relfile} present"

# Same reading rules as os_release_get in files/just/lib/keel-common.sh: the
# first KEY= line, quotes removed, the file is never sourced.
rel_get() {
    local line
    line="$(grep -m1 "^$1=" "${tmp}/release" || true)"
    line="${line#*=}"
    line="${line%\"}"; line="${line#\"}"
    line="${line%\'}"; line="${line#\'}"
    printf '%s' "${line}"
}

check_eq() { # KEY EXPECTED
    local got
    got="$(rel_get "$1")"
    if [[ -z "${got}" ]]; then
        fail "$1 is missing from extension-release"
    elif [[ -n "$2" && "${got}" != "$2" ]]; then
        fail "$1='${got}', expected '$2'"
    else
        ok "$1=${got}"
    fi
}

check_eq ID "${host_id}"
check_eq SYSEXT_ID "${name}"
check_eq SYSEXT_LEVEL "${level}"
check_eq SYSEXT_VERSION_ID ""
[[ -n "${arch}" ]] || check_eq ARCHITECTURE ""

ver="$(rel_get SYSEXT_VERSION_ID)"
if [[ -n "${ver}" && ! "${ver}" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]]; then
    fail "SYSEXT_VERSION_ID='${ver}' is not two to four decimal components"
fi
lvl="$(rel_get SYSEXT_LEVEL)"
if [[ -n "${lvl}" && ! "${lvl}" =~ ^[A-Za-z0-9._-]+$ ]]; then
    fail "SYSEXT_LEVEL='${lvl}' has characters ujust refuses (allowed: A-Za-z0-9._-)"
fi
if [[ -n "${arch}" ]]; then
    case "${arch}" in
        x86_64) want_arch=x86-64 ;;
        aarch64) want_arch=arm64 ;;
        *) want_arch="" ; fail "unknown --arch '${arch}'" ;;
    esac
    [[ -z "${want_arch}" ]] || check_eq ARCHITECTURE "${want_arch}"
fi
while IFS= read -r key; do
    case "${key}" in
        ID | SYSEXT_ID | SYSEXT_LEVEL | SYSEXT_VERSION_ID | ARCHITECTURE | EXTENSION_RELOAD_MANAGER) ;;
        '' | \#*) ;;
        *) warn "extension-release has an unexpected key '${key}'" ;;
    esac
done < <(sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p;/^#/p' "${tmp}/release")

# ── content checks ────────────────────────────────────────────────────────

if [[ "${can_list}" -eq 1 ]]; then
    top="$(list_dir / | grep -v -x -e usr -e opt -e lost+found || true)"
    if [[ -n "${top}" ]]; then
        fail "content outside usr/ and opt/ is not merged by systemd-sysext: $(tr '\n' ' ' <<<"${top}")"
    else
        ok "content is below usr/ and opt/ only"
    fi

    for idmap in newuidmap newgidmap; do
        for d in /usr/bin /usr/sbin; do
            if grep -qx "${idmap}" < <(list_dir "${d}" 2>/dev/null || true); then
                fail "${d}/${idmap} is in the image; the base image provides it with capabilities (see just check-caps)"
            fi
        done
    done
    ok "no newuidmap/newgidmap in the image (the base gives them cap_setuid,cap_setgid=ep; check with: just check-caps)"

    for scope in system user; do
        udir="/usr/lib/systemd/${scope}"
        pdir="/usr/lib/systemd/${scope}-preset"
        presets=""
        while IFS= read -r f; do
            [[ -n "${f}" ]] || continue
            presets+="$(get_file "${pdir}/${f}" || true)"$'\n'
        done < <(list_dir "${pdir}" 2>/dev/null || true)

        mapfile -t units < <(list_dir "${udir}" 2>/dev/null | grep -E '\.(service|socket|timer|path|target)$' || true)
        for u in "${units[@]}"; do
            [[ -n "${u}" ]] || continue
            content="$(get_file "${udir}/${u}" || true)"
            grep -Eq '^[[:space:]]*\[Install\][[:space:]]*(#.*)?$' <<<"${content}" || continue
            if awk -v u="${u}" '$1 == "disable" && $2 == u { f = 1 } END { exit !f }' <<<"${presets}"; then
                ok "${scope} unit ${u} is disabled by preset"
            else
                fail "${scope} unit ${u} has [Install] but no 'disable ${u}' preset in ${pdir}"
            fi
        done
        wants="$(list_dir "${udir}" 2>/dev/null | grep -E '\.(wants|requires)$' || true)"
        if [[ -n "${wants}" ]]; then
            fail "${scope} units are enabled by link: ${wants//$'\n'/ }"
        fi
    done
else
    warn "dump.erofs/sfdisk not available: content and preset checks skipped"
fi

# ── image checks ──────────────────────────────────────────────────────────

if [[ "${mode}" == image ]]; then
    sumfile="${target}.sha256"
    if [[ -f "${sumfile}" ]]; then
        want="$(awk '{print $1}' "${sumfile}")"
        file_in_sum="$(awk '{print $2}' "${sumfile}")"
        got="$(sha256sum -- "${target}" | awk '{print $1}')"
        if [[ "${want}" == "${got}" && "${file_in_sum}" == "$(basename -- "${target}")" ]]; then
            ok "$(basename -- "${sumfile}") matches"
        else
            fail "$(basename -- "${sumfile}") does not match the image (or names another file)"
        fi
        if [[ "$(wc -l <"${sumfile}")" -ne 1 || "$(tr -cd ' ' <"${sumfile}" | wc -c)" -ne 2 ]]; then
            fail "$(basename -- "${sumfile}") is not '<hex>  <file>'"
        fi
    else
        warn "no $(basename -- "${sumfile}") next to the image"
    fi

    if command -v veritysetup >/dev/null 2>&1 && command -v sfdisk >/dev/null 2>&1; then
        rstart="" rsize="" ruuid="" vstart="" vsize="" vuuid=""
        while read -r _ start size type uuid; do
            if [[ "${type^^}" =~ ${root_guid_re} ]]; then
                rstart="${start}" rsize="${size}" ruuid="${uuid}"
            elif [[ "${type^^}" =~ ${verity_guid_re} ]]; then
                vstart="${start}" vsize="${size}" vuuid="${uuid}"
            fi
        done < <(parts)
        if [[ -n "${vstart}" && -n "${rstart}" ]]; then
            dd if="${target}" of="${tmp}/data" bs=512 skip="${rstart}" count="${rsize}" status=none
            dd if="${target}" of="${tmp}/hash" bs=512 skip="${vstart}" count="${vsize}" status=none
            # systemd-repart derives the partition UUIDs from the root hash:
            # the first 128 bits become the data UUID, the last 128 the hash UUID.
            roothash="$(tr -d - <<<"${ruuid}${vuuid}" | tr 'A-F' 'a-f')"
            if veritysetup verify "${tmp}/data" "${tmp}/hash" "${roothash}" >/dev/null 2>&1; then
                ok "dm-verity hash tree verifies (root hash ${roothash})"
            else
                fail "dm-verity hash tree does not verify against the partition UUIDs"
            fi
        else
            warn "no verity partition in the image"
        fi
    else
        warn "veritysetup/sfdisk not available: dm-verity check skipped"
    fi
fi

if [[ "${fails}" -ne 0 ]]; then
    echo "verify.sh: ${fails} check(s) failed" >&2
    exit 1
fi
echo "verify.sh: all checks passed"
