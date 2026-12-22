#!/usr/bin/env bash
# Shared helpers for the Keel installer. Source this file; do not execute it.
# Licensed under Apache-2.0 (see repository LICENSE).
#
# First-user hand-off contract: the installer writes four files under
# <var>/lib/keel/first-user/ on the installed system and the image's
# keel-first-user.service turns them into an account on first boot.
#   name            login name
#   groups          comma-separated supplementary groups
#   password-hash   crypt(3) hash (optional, never a plaintext password)
#   authorized_keys SSH public keys (optional)
# At least one of password-hash or authorized_keys is required.

keel_die() { printf 'keel-installer: error: %s\n' "$*" >&2; exit 1; }
keel_msg() { printf 'keel-installer: %s\n' "$*" >&2; }

keel_validate_fs() {
    case "$1" in
        xfs | btrfs) ;;
        *) keel_die "unsupported filesystem '$1' (use xfs or btrfs)" ;;
    esac
}

keel_validate_user() {
    [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || keel_die "invalid user name '$1'"
    [[ "$1" != root ]] || keel_die "the first user must not be root"
}

keel_validate_groups() {
    [[ "$1" =~ ^[a-z_][a-z0-9_-]*(,[a-z_][a-z0-9_-]*)*$ ]] || keel_die "invalid group list '$1'"
}

# Accepts only a single-line crypt(3) hash ($id$salt$hash). Rejects anything
# else so a plaintext password or extra lines (e.g. a passwd entry for root)
# cannot be passed by mistake.
keel_validate_hash_file() {
    local f=$1 h n
    [[ -r "$f" ]] || keel_die "cannot read password hash file '$f'"
    n=$(grep -cve '^[[:space:]]*$' "$f" || true)
    [[ $n == 1 ]] || keel_die "password hash file '$f' must contain exactly one non-empty line (got $n)"
    h=$(head -n1 "$f")
    [[ "$h" =~ ^\$[0-9a-z]+(\$[^\$:[:space:]]+)?\$[^\$:[:space:]]+\$[^\$:[:space:]]+$ ]] \
        || keel_die "password hash file '$f' does not contain a crypt(3) hash (generate one with: openssl passwd -6)"
}

keel_validate_key_file() {
    local f=$1
    [[ -r "$f" ]] || keel_die "cannot read SSH public key file '$f'"
    grep -Eq '^(ssh-(ed25519|rsa)|ecdsa-sha2-[a-z0-9]+|sk-(ssh-ed25519|ecdsa-sha2-nistp256)@openssh\.com) ' "$f" \
        || keel_die "'$f' contains no SSH public key"
    ! grep -q 'PRIVATE KEY' "$f" || keel_die "'$f' looks like a private key"
}

# keel_write_first_user <var-dir> <name> <groups> <hash-file|""> <key-file|"">
keel_write_first_user() {
    local var=$1 name=$2 groups=$3 hashf=$4 keyf=$5 d
    [[ -n "$hashf" || -n "$keyf" ]] || keel_die "provide an SSH public key file or a password hash file"
    d="$var/lib/keel/first-user"
    install -d -m 0700 "$d"
    printf '%s\n' "$name" >"$d/name"
    printf '%s\n' "$groups" >"$d/groups"
    if [[ -n "$hashf" ]]; then
        keel_validate_hash_file "$hashf"
        # Never copy the input file verbatim: only the validated single hash line.
        printf '%s\n' "$(head -n1 "$hashf")" >"$d/password-hash"
        chmod 0600 "$d/password-hash"
    fi
    if [[ -n "$keyf" ]]; then
        install -m 0600 "$keyf" "$d/authorized_keys"
    fi
    chmod 0600 "$d"/*
}

# Print the /var directory of the first ostree stateroot below mount point $1.
keel_find_var() {
    local root=$1 v
    for v in "$root"/ostree/deploy/*/var; do
        [[ -d "$v" ]] && { printf '%s\n' "$v"; return 0; }
    done
    return 1
}
