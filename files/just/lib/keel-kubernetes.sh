#!/usr/bin/env bash
# Usage: keel-kubernetes.sh install k3s|kubeadm   |   keel-kubernetes.sh remove [k3s|kubeadm|all]
set -euo pipefail
here="$(dirname -- "${BASH_SOURCE[0]}")"
# shellcheck source=keel-common.sh
. "${here}/keel-common.sh"

action="${1:-}"
flavor="${2:-}"
case "${action}" in
    install)
        [[ "${flavor}" == k3s || "${flavor}" == kubeadm ]] || die "choose a flavor: k3s or kubeadm"
        install_sysext "keel-${flavor}"
        if [[ "${flavor}" == kubeadm ]]; then
            info "kubelet is enabled but idle until you run 'kubeadm init' or 'kubeadm join'."
        fi
        ;;
    remove)
        flavor="${flavor:-all}"
        case "${flavor}" in
            k3s | kubeadm) remove_sysext "keel-${flavor}" ;;
            all)
                need_root
                remove_sysext keel-k3s
                remove_sysext keel-kubeadm
                ;;
            *) die "choose k3s, kubeadm or all" ;;
        esac
        info "cluster state (/var/lib/rancher, /etc/kubernetes, /var/lib/kubelet) was left in place."
        ;;
    *) die "usage: keel-kubernetes.sh install|remove [flavor]" ;;
esac
