# vim: set ft=make :

# Install a Kubernetes sysext: flavor is k3s or kubeadm
[group('Keel')]
[no-exit-message]
kubernetes $flavor:
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-kubernetes.sh" install "${flavor}"

# Remove a Kubernetes sysext: flavor is k3s, kubeadm or all
[group('Keel')]
[no-exit-message]
kubernetes-remove $flavor="all":
    #!/usr/bin/env bash
    set -euo pipefail
    exec "{{ keel_lib }}/keel-kubernetes.sh" remove "${flavor}"
