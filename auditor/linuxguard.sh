#!/usr/bin/env bash
# WHAT THIS FILE CONTAINS (in plain English):
#   The MAIN program of LinuxGuard: the one you run.
#   It does these things, in order:
#     1. reads the command-line options (--root, --output, --help),
#     2. shows the system name and whether you run as root,
#     3. loads the helper files from the lib/ folder,
#     4. runs the four audit modules (users, ssh, network, firewall),
#     5. prints a summary (how many OK / WARN / UNVERIFIABLE),
#     6. writes a JSON report (report.json) in the output folder.
#   Examples:
#     ./linuxguard.sh                 audit the real machine
#     sudo ./linuxguard.sh            audit with root rights (more checks possible)
#     ./linuxguard.sh --root ./fake   audit a fake folder tree (used for tests)

set -u            # stop with an error if a variable is used before being set
set -o pipefail   # a chain "a | b" fails if any command inside it fails

LINUXGUARD_VERSION="0.2.0"                         # version of the program
ROOT_PREFIX="${LINUXGUARD_ROOT:-/}"     # folder treated as "/" (default: the real system)
OUTPUT_DIR="./output"                   # folder for generated files (reports, later)

# Folder that contains THIS script, so lib/ is found wherever we run it from
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# usage: prints the help text
usage() {
    echo "Usage: linuxguard.sh [--root DIR] [--output DIR] [--help]"
    echo "  --root DIR     treat DIR as the system root (default: /)"
    echo "  --output DIR   folder for generated files (default: ./output)"
    echo "  --help         show this help"
}

# Read the command-line options. $# = number of arguments still to read.
while [ $# -gt 0 ]; do
    case "$1" in                        # $1 is the first remaining argument
        --root)
            # The option needs a value after it: stop with an error if it is missing
            if [ $# -lt 2 ]; then echo "Error: --root needs a folder" >&2; exit 2; fi
            ROOT_PREFIX="$2"            # $2 is the value that follows --root
            shift 2                     # remove both arguments from the list
            ;;
        --output)
            if [ $# -lt 2 ]; then echo "Error: --output needs a folder" >&2; exit 2; fi
            OUTPUT_DIR="$2"             # save the chosen output folder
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
    . "$OS_FILE"                        # loading it defines the variable PRETTY_NAME
    echo "Detected system: ${PRETTY_NAME:-unknown}"
    REPORT_SYSTEM="${PRETTY_NAME:-unknown}"   # remembered for the JSON report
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

mkdir -p "$OUTPUT_DIR"                  # create the output folder if it is missing
echo "Output folder: $OUTPUT_DIR"

# Run the audit modules, each one under its own title
echo; echo "Module: users";    run_users_module
echo; echo "Module: ssh";      run_ssh_module
echo; echo "Module: network";  run_network_module
echo; echo "Module: firewall"; run_firewall_module

print_summary                           # final counts

# Write the JSON report (the only file the audit creates)
REPORT_FILE="${OUTPUT_DIR%/}/report.json"
write_json_report "$REPORT_FILE"
# If started with sudo, give the report back to the real user, so a normal
# user can still overwrite it later. SUDO_UID/SUDO_GID are set by sudo itself.
if [ -n "${SUDO_UID:-}" ]; then
    chown "${SUDO_UID}:${SUDO_GID:-$SUDO_UID}" "$OUTPUT_DIR" "$REPORT_FILE" 2>/dev/null || true
fi
echo
echo "JSON report written: $REPORT_FILE"