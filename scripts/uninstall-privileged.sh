#!/bin/bash -p
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
if (( EUID != 0 || $# != 0 )); then
    echo "Run sudo ./scripts/uninstall-privileged.sh" >&2
    exit 1
fi
# Remove permission before removing the executable.
rm -f -- /etc/sudoers.d/linuxguard-audit-v040
/usr/sbin/visudo -c
rm -rf -- /opt/linuxguard-privileged-v040
echo "Privileged audit helper removed. Reports and SSH settings are unchanged."
