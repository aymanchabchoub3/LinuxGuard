#!/usr/bin/env bash
# =============================================================================
# FILE: auditor/linuxguard.sh
#
# WHAT THIS FILE CONTAINS (in plain English):
#   The MAIN program of LinuxGuard: the one you run.
#   It does these things, in order:
#     1. reads the command-line options (--root, --output, --help),
#     2. shows the system name and whether you run as root,
#     3. loads the helper files from the lib/ folder,
#     4. runs the four audit modules (users, ssh, network, firewall),
#     5. prints a summary (how many OK / WARN / UNVERIFIABLE),
#     6. writes a JSON report (report.json) in the output folder.
#   It is READ-ONLY: the only thing it creates is its own output folder.
#
#   Examples:
#     ./linuxguard.sh                 audit the real machine
#     sudo ./linuxguard.sh            audit with root rights (more checks possible)
#     ./linuxguard.sh --root ./fake   audit a fake folder tree (used for tests)
# =============================================================================

set -u            # stop with an error if a variable is used before being set
set -o pipefail   # a chain "a | b" fails if any command inside it fails

LINUXGUARD_VERSION="0.4.0"                         # version of the program
ROOT_PREFIX="${LINUXGUARD_ROOT:-/}"     # folder treated as "/" (default: the real system)
OUTPUT_BASE="./output"
OUTPUT_DIR=""
OUTPUT_EXPLICIT=0                   # folder for generated files (reports, later)

# Folder that contains THIS script, so lib/ is found wherever we run it from
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# usage: prints the help text
usage() {
    echo "Usage: linuxguard.sh [--root DIR] [--output DIR] [--help]"
    echo "  --root DIR     treat DIR as the system root (default: /)"
    echo "  --output DIR   specific report directory (default: unique directory under ./output)"
    echo "  --help         show this help"
}

# Read the command-line options. $# = number of arguments still to read.
while [ $# -gt 0 ]; do
    case "$1" in                        # $1 is the first remaining argument
        --root)
            # The option needs a value after it: stop with an error if it is missing
            if [ $# -lt 2 ] || [ -z "$2" ]; then echo "Error: --root needs a folder" >&2; exit 2; fi
            ROOT_PREFIX="$2"            # $2 is the value that follows --root
            shift 2                     # remove both arguments from the list
            ;;
        --output)
            if [ $# -lt 2 ] || [ -z "$2" ]; then echo "Error: --output needs a folder" >&2; exit 2; fi
            OUTPUT_DIR="$2"
            OUTPUT_EXPLICIT=1             # save the chosen output folder
            shift 2                     # remove both arguments from the list
            ;;
        -h|--help)
            usage                       # show the help
            exit 0                      # stop successfully
            ;;
        *)
            echo "Error: unknown option: $1" >&2   # >&2 prints on the error channel
            usage                       # remind how to use the program
            exit 2                      # stop with an error code
            ;;
    esac
done

# The chosen root must be an existing folder (-d tests "is a directory")
if [ ! -d "$ROOT_PREFIX" ]; then
    echo "Error: root folder not found: $ROOT_PREFIX" >&2
    exit 2
fi

ROOT_PREFIX="$(cd -- "$ROOT_PREFIX" && pwd -P)" || exit 2

# Load the helper files. The dot "." runs a file inside this script so that
# its functions become available here. common.sh must come first.
. "${SCRIPT_DIR}/lib/common.sh"         # record_result and print_summary
. "${SCRIPT_DIR}/lib/users.sh"          # users module
. "${SCRIPT_DIR}/lib/ssh.sh"            # ssh module
. "${SCRIPT_DIR}/lib/network.sh"        # network module
. "${SCRIPT_DIR}/lib/firewall.sh"       # firewall module

echo "LinuxGuard v${LINUXGUARD_VERSION}"
echo "Read-only audit: no system file will be modified."   # our own report file is the only thing written

# Detect the Linux distribution by reading the os-release file
OS_FILE="${ROOT_PREFIX%/}/etc/os-release"
if [ -r "$OS_FILE" ]; then              # -r tests "the file is readable"
    REPORT_SYSTEM=$(awk '/^PRETTY_NAME=/{sub(/^PRETTY_NAME=/,""); sub(/^"/,""); sub(/"$/,""); print; exit}' "$OS_FILE")
    REPORT_SYSTEM="${REPORT_SYSTEM:-unknown}"
    echo "Detected system: $REPORT_SYSTEM"
else
    echo "Warning: cannot read os-release"
    REPORT_SYSTEM="unknown"
fi
REPORT_HOST="$(hostname 2>/dev/null || echo unknown)"   # machine name for the report

# Detect whether we run as root (root always has the user number 0)
if [ "$(id -u)" -eq 0 ]; then
    echo "Privileges: root"
    REPORT_PRIVILEGES="root"
else
    echo "Privileges: normal user (some checks will be UNVERIFIABLE)"
    REPORT_PRIVILEGES="normal user"
fi

umask 077
# The default history directory is unique even for simultaneous audits.
if [ "$OUTPUT_EXPLICIT" -eq 0 ]; then
    if [ ! -e "$OUTPUT_BASE" ]; then
        mkdir -- "$OUTPUT_BASE" || exit 1
        if [ -n "${SUDO_UID:-}" ]; then
            chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" "$OUTPUT_BASE" || exit 1
        fi
    fi
    [ -d "$OUTPUT_BASE" ] && [ ! -L "$OUTPUT_BASE" ] || {
        echo "Error: invalid output base" >&2; exit 1;
    }
    AUDIT_TIMESTAMP=$(date -u +%Y%m%d_%H%M%S)
    OUTPUT_DIR=$(mktemp -d -- "$OUTPUT_BASE/audit_${AUDIT_TIMESTAMP}_XXXXXX") || exit 1
else
    if [ ! -e "$OUTPUT_DIR" ]; then
        mkdir -p -- "$OUTPUT_DIR" || exit 1
        if [ -n "${SUDO_UID:-}" ]; then
            chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" "$OUTPUT_DIR" || exit 1
        fi
    fi
    [ -d "$OUTPUT_DIR" ] && [ ! -L "$OUTPUT_DIR" ] || { echo "Error: output is a symlink" >&2; exit 1; }
fi
echo "Output folder: $OUTPUT_DIR"

# Run the audit modules, each one under its own title
echo; echo "Module: users";    run_users_module
echo; echo "Module: ssh";      run_ssh_module
echo; echo "Module: network";  run_network_module
echo; echo "Module: firewall"; run_firewall_module

print_summary                           # final counts

# Write the JSON report (the only file the audit creates)
REPORT_FILE="${OUTPUT_DIR%/}/report.json"
# Write to a private temporary file, then publish the completed report atomically.
REPORT_TMP=$(mktemp -- "$OUTPUT_DIR/.report.XXXXXX") || exit 1
trap 'rm -f -- "$REPORT_TMP"' EXIT
if ! write_json_report "$REPORT_TMP"; then
    echo "Error: cannot write report" >&2
    exit 1
fi
if [ -n "${SUDO_UID:-}" ]; then
    chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" "$REPORT_TMP" || exit 1
fi
mv -fT -- "$REPORT_TMP" "$REPORT_FILE" || exit 1
trap - EXIT
if [ -n "${SUDO_UID:-}" ] && [ "$OUTPUT_EXPLICIT" -eq 0 ]; then
    chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" "$OUTPUT_DIR" || exit 1
fi
echo
echo "JSON report written: $REPORT_FILE"
