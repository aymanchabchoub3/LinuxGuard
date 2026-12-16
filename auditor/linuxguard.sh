#!/usr/bin/env bash

set -u
set -o pipefail

LINUXGUARD_VERSION="0.2.0"
ROOT_PREFIX="${LINUXGUARD_ROOT:-/}"

OUTPUT_BASE="./output"
OUTPUT_DIR=""
OUTPUT_EXPLICIT=0

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    echo "Usage: linuxguard.sh [--root DIR] [--output DIR] [--help]"
    echo
    echo "Options:"
    echo "  --root DIR     Treat DIR as the system root (default: /)"
    echo "  --output DIR   Save the report in a specific directory"
    echo "  --help         Show this help"
    echo
    echo "Default behavior:"
    echo "  Each audit creates a unique directory inside ./output/"
    echo "  Previous audit reports are preserved."
    echo
    echo "Examples:"
    echo "  ./auditor/linuxguard.sh"
    echo "  sudo ./auditor/linuxguard.sh"
    echo "  ./auditor/linuxguard.sh --output ./output/custom"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root)
            if [ $# -lt 2 ]; then echo "Error: --root needs a folder" >&2; exit 2; fi
            ROOT_PREFIX="$2"
            shift 2
            ;;
        --output)
            if [ $# -lt 2 ] || [ -z "$2" ]; then
                echo "Error: --output needs a folder" >&2
                exit 2
            fi
            OUTPUT_DIR="$2"
            OUTPUT_EXPLICIT=1
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: unknown option: $1" >&2
            usage
            exit 2
            ;;
    esac
done

if [ ! -d "$ROOT_PREFIX" ]; then
    echo "Error: root folder not found: $ROOT_PREFIX" >&2
    exit 2
fi

. "${SCRIPT_DIR}/lib/common.sh"
. "${SCRIPT_DIR}/lib/users.sh"
. "${SCRIPT_DIR}/lib/ssh.sh"
. "${SCRIPT_DIR}/lib/network.sh"
. "${SCRIPT_DIR}/lib/firewall.sh"

echo "LinuxGuard v${LINUXGUARD_VERSION}"
echo "Read-only audit: no system file will be modified."

OS_FILE="${ROOT_PREFIX%/}/etc/os-release"
if [ -r "$OS_FILE" ]; then
    . "$OS_FILE"
    echo "Detected system: ${PRETTY_NAME:-unknown}"
    REPORT_SYSTEM="${PRETTY_NAME:-unknown}"
else
    echo "Warning: cannot read os-release"
    REPORT_SYSTEM="unknown"
fi
REPORT_HOST="$(hostname 2>/dev/null || echo unknown)"

if [ "$(id -u)" -eq 0 ]; then
    echo "Privileges: root"
    REPORT_PRIVILEGES="root"
else
    echo "Privileges: normal user (some checks will be UNVERIFIABLE)"
    REPORT_PRIVILEGES="normal user"
fi

umask 077

if [ "$OUTPUT_EXPLICIT" -eq 0 ]; then
    if ! mkdir -p -- "$OUTPUT_BASE"; then
        echo "Error: cannot create output base directory" >&2
        exit 1
    fi

    if [ -n "${SUDO_UID:-}" ] &&
       [ "$(id -u)" -eq 0 ] &&
       [ "$(stat -c '%u' -- "$OUTPUT_BASE")" = "0" ]; then

        chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" \
            "$OUTPUT_BASE" || {
                echo "Error: cannot set output directory ownership" >&2
                exit 1
            }
    fi

    AUDIT_TIMESTAMP="$(date -u +%Y%m%d_%H%M%S)"

    if ! OUTPUT_DIR=$(mktemp -d -- \
        "${OUTPUT_BASE%/}/audit_${AUDIT_TIMESTAMP}_XXXXXX"); then

        echo "Error: cannot create unique audit directory" >&2
        exit 1
    fi
else
    if ! mkdir -p -- "$OUTPUT_DIR"; then
        echo "Error: cannot create output folder: $OUTPUT_DIR" >&2
        exit 1
    fi
fi

echo "Output folder: $OUTPUT_DIR"

echo; echo "Module: users";    run_users_module
echo; echo "Module: ssh";      run_ssh_module
echo; echo "Module: network";  run_network_module
echo; echo "Module: firewall"; run_firewall_module

print_summary

REPORT_FILE="${OUTPUT_DIR%/}/report.json"

if ! write_json_report "$REPORT_FILE"; then
    echo "Error: cannot write JSON report: $REPORT_FILE" >&2
    exit 1
fi

if [ -n "${SUDO_UID:-}" ]; then
    if ! chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" \
        "$OUTPUT_DIR" "$REPORT_FILE"; then

        echo "Warning: cannot change report ownership" >&2
    fi
fi

echo
echo "JSON report written: $REPORT_FILE"

write_json_report "$REPORT_FILE"
if [ -n "${SUDO_UID:-}" ]; then
    chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" "$OUTPUT_DIR" "$REPORT_FILE" 2>/dev/null || true
fi
echo
echo "JSON report written: $REPORT_FILE"
