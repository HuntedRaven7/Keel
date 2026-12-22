# vim: set ft=make :

alias upgrade := update

# Enroll the NVIDIA module signing key for Secure Boot (optional cert path)
[group('Keel')]
[no-exit-message]
nvidia-mok $cert="/etc/pki/akmods/certs/akmods-ublue.der":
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

# Update the OS with uupd, then refresh installed sysexts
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
