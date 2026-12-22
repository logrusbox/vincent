#!/bin/sh
# Configure dependencies already installed from the authenticated Debian bundle.
set -eu
service_user=vincent
install -d -o root -g "$service_user" -m 0750 /var/lib/vincent-install
systemctl enable --now NetworkManager
sh "$(dirname "$0")/provision-container.sh"
