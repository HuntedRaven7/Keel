# Install: /usr/share/factory/etc/profile.d/10-keel-prompt.sh
# shellcheck shell=bash
# Ubuntu-style prompt (user@host:path$) and bash-completion. Interactive bash only.
[ -n "${BASH_VERSION:-}" ] || return 0
case $- in
*i*) ;;
*) return 0 ;;
esac

if [ "$(id -u)" -eq 0 ]; then
    _keel_end='#'
else
    _keel_end='$'
fi
PS1="\[\e[01;32m\]\u@\h\[\e[00m\]:\[\e[01;34m\]\w\[\e[00m\]${_keel_end} "
unset _keel_end

# bash-completion (package: bash-completion)
if ! shopt -oq posix; then
    if [ -r /usr/share/bash-completion/bash_completion ]; then
        . /usr/share/bash-completion/bash_completion
    elif [ -r /etc/bash_completion ]; then
        . /etc/bash_completion
    fi
fi
