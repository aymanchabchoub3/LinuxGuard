#!/bin/bash -p
set -euo pipefail

if (( EUID != 0 || $# != 0 )); then
    echo "Root privileges required; no arguments accepted." >&2
    exit 1
fi

export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
cd /
work=$(/usr/bin/mktemp -d /tmp/linuxguard-root.XXXXXXXX)
trap '/usr/bin/rm -rf -- "$work"' EXIT
/usr/bin/timeout --kill-after=5s 150s /usr/bin/env -i \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C \
    /bin/bash /opt/linuxguard-privileged-v040/linuxguard.sh \
    --root / --output "$work/report" </dev/null >&2
/usr/bin/cat "$work/report/report.json"
