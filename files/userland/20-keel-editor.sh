# Install: /usr/share/factory/etc/profile.d/20-keel-editor.sh
# nano is the default editor. Users override EDITOR in ~/.bashrc or ~/.profile.
export EDITOR="${EDITOR:-nano}"
export VISUAL="${VISUAL:-$EDITOR}"
