# vim: set ft=make :

# Install the Docker sysext, enable it and add you to the docker group
[group('Keel')]
[no-exit-message]
docker:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-sysext.sh" install keel-docker

# Unmerge and remove the Docker sysext (keeps /var/lib/docker)
[group('Keel')]
[no-exit-message]
docker-remove:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-sysext.sh" remove keel-docker

# Set up rootless Docker for your user
[group('Keel')]
[no-exit-message]
docker-rootless:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-docker-rootless.sh"
