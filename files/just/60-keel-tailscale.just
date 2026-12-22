# vim: set ft=make :

# Install the Tailscale sysext and enable tailscaled
[group('Keel')]
[no-exit-message]
tailscale:
    #!/usr/bin/env bash
    set -euo pipefail
    "{{ keel_lib }}/keel-sysext.sh" install keel-tailscale
    echo "Next: sudo tailscale up"

# Remove the Tailscale sysext
[group('Keel')]
[no-exit-message]
tailscale-remove:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-sysext.sh" remove keel-tailscale
