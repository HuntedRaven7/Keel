# vim: set ft=make :

# Install the NetBird sysext and enable the netbird service
[group('Keel')]
[no-exit-message]
netbird:
    #!/usr/bin/env bash
    set -euo pipefail
    "{{ keel_lib }}/keel-sysext.sh" install keel-netbird
    echo "Next: sudo netbird up"

# Remove the NetBird sysext
[group('Keel')]
[no-exit-message]
netbird-remove:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-sysext.sh" remove keel-netbird
