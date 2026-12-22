# vim: set ft=make :
# Keel ujust entry point. projectbluefin/common imports 60-custom.just, so this
# file pulls in the Keel recipe files that sit next to it.

keel_lib := source_directory() / "lib"

import? "60-keel-docker.just"
import? "60-keel-kubernetes.just"
import? "60-keel-tailscale.just"
import? "60-keel-netbird.just"
import? "60-keel-system.just"
import? "60-keel-firewall.just"
