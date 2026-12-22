# vim: set ft=make :

alias upgrade := update

# PLACEHOLDER: not a real key path. TODO(#7): set to the NVIDIA variant's signing key.
nvidia_mok_key := "/PLACEHOLDER/keel-nvidia-signing-key.der"

# Enroll the NVIDIA module signing key for Secure Boot (optional cert path)
[group('Keel')]
[no-exit-message]
nvidia-mok $cert=nvidia_mok_key:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-nvidia-mok.sh" "${cert}"

# Fetch Homebrew into /home/linuxbrew on demand
[group('Keel')]
[no-exit-message]
brew:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-brew.sh"

# Update the OS with uupd, then refresh installed sysexts unless a reboot is pending
[group('Keel')]
[no-exit-message]
update:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-update.sh"

# Show host SYSEXT_LEVEL, merged extensions and installed Keel sysexts
[group('Keel')]
[no-exit-message]
sysext-status:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-sysext-status.sh"

# Refresh installed Keel sysexts for the booted SYSEXT_LEVEL
[group('Keel')]
[no-exit-message]
sysext-update:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-sysext-update.sh"
