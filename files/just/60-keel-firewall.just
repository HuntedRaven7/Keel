# vim: set ft=make :

# Open a firewall port: open-port PORT [tcp|udp]
[group('Keel')]
[no-exit-message]
open-port $port $proto="tcp":
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-port.sh" open "${port}" "${proto}"

# Close a port opened with open-port: close-port PORT [tcp|udp]
[group('Keel')]
[no-exit-message]
close-port $port $proto="tcp":
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-port.sh" close "${port}" "${proto}"
