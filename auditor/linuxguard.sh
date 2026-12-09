#!/usr/bin/env bash
# LinuxGuard: read-only Linux security audit (skeleton).
# This script never modifies system files.

set -u          # error on undefined variables
set -o pipefail # a pipeline fails if any command in it fails

VERSION="0.1.0-skeleton"
ROOT_PREFIX="${LINUXGUARD_ROOT:-/}"   # tests will override this with --root
OUTPUT_DIR="./output"

echo "LinuxGuard v${VERSION}"
echo "Read-only audit: no system file will be modified."

# Detect the distribution
OS_FILE="${ROOT_PREFIX%/}/etc/os-release"
if [ -r "$OS_FILE" ]; then
    # shellcheck disable=SC1090
    . "$OS_FILE"
    echo "Detected system: ${PRETTY_NAME:-unknown}"
else
    echo "Warning: cannot read os-release"
fi

# Detect whether we run as root
if [ "$(id -u)" -eq 0 ]; then
    echo "Privileges: root"
else
    echo "Privileges: normal user (some checks will be UNVERIFIABLE)"
fi

# Create the output folder if needed (the only thing this script writes)
mkdir -p "$OUTPUT_DIR"
echo "Output folder: $OUTPUT_DIR"
