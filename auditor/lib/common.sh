#!/usr/bin/env bash
# =============================================================================
# FILE: auditor/lib/common.sh
#
# WHAT THIS FILE CONTAINS (in plain English):
#   The shared "toolbox" used by every audit module. It contains:
#     - load_control_info : a table with the fixed facts of every control
#                           (module, title, risk, recommendation). It mirrors
#                           docs/controls.md and the dashboard's fake-audit.ts.
#     - root_path         : builds a file path that respects the --root option.
#     - mode_is_at_most   : tells if file permissions are "as strict or stricter" than a limit.
#     - record_result     : every control calls it to report what it found.
#                           It prints the result AND remembers it in memory.
#     - print_summary     : prints how many controls are OK / WARN / UNVERIFIABLE.
#     - write_json_report : writes everything remembered into a JSON file that
#                           the dashboard can read (decision D-004).
#   This file never checks the system itself and never modifies it.
#   It is loaded first by linuxguard.sh, before the modules.
# =============================================================================

# Bash arrays are lists. The same position in each list belongs to the same control.
RESULT_IDS=()              # control ids, example: USR-001
RESULT_MODULES=()          # modules: users, ssh, network, firewall
RESULT_TITLES=()           # short titles
RESULT_STATUSES=()         # OK, WARN or UNVERIFIABLE
RESULT_RISKS=()            # HIGH, MEDIUM, LOW or INFO
RESULT_FINDINGS=()         # what was found, in one sentence
RESULT_RECOMMENDATIONS=()  # what to do about it (advice only, never applied)
RESULT_EVIDENCES=()        # the raw value that was read (the proof)

# load_control_info ID
# Fills four variables with the fixed facts of the control ID.
load_control_info() {
    case "$1" in                       # compare the id with each case below
        USR-001) CTRL_MODULE="users";    CTRL_TITLE="Only root has UID 0";              CTRL_RISK="HIGH"
                 CTRL_ADVICE="Investigate every extra UID 0 account, then remove it or give it a normal UID." ;;
        USR-003) CTRL_MODULE="users";    CTRL_TITLE="/etc/passwd permissions";          CTRL_RISK="MEDIUM"
                 CTRL_ADVICE="The file should be 644 and owned by root." ;;
        USR-004) CTRL_MODULE="users";    CTRL_TITLE="/etc/sudoers permissions";         CTRL_RISK="HIGH"
                 CTRL_ADVICE="The file should be 440 and owned by root." ;;
        USR-005) CTRL_MODULE="users";    CTRL_TITLE="SUID binaries";                    CTRL_RISK="MEDIUM"
                 CTRL_ADVICE="Review any SUID file that is not part of a standard package." ;;
        USR-002) CTRL_MODULE="users";    CTRL_TITLE="/etc/shadow permissions";          CTRL_RISK="HIGH"
                 CTRL_ADVICE="Restrict the file to 640 root:shadow so users cannot read password hashes." ;;
        NET-001) CTRL_MODULE="network";  CTRL_TITLE="Ports exposed on all interfaces";  CTRL_RISK="MEDIUM"
                 CTRL_ADVICE="Bind services to 127.0.0.1 when remote access is not needed, or block them with the firewall." ;;
        NET-002) CTRL_MODULE="network";  CTRL_TITLE="Listening services review";        CTRL_RISK="INFO"
                 CTRL_ADVICE="Run the audit as root to see which process owns each port." ;;
        SSH-001) CTRL_MODULE="ssh";      CTRL_TITLE="Root login over SSH";              CTRL_RISK="HIGH"
                 CTRL_ADVICE="Set \"PermitRootLogin no\", check that a normal admin account can log in, then reload SSH." ;;
        SSH-002) CTRL_MODULE="ssh";      CTRL_TITLE="Password authentication";          CTRL_RISK="MEDIUM"
                 CTRL_ADVICE="Set up SSH keys first, then set \"PasswordAuthentication no\"." ;;
        SSH-003) CTRL_MODULE="ssh";      CTRL_TITLE="Empty passwords";                  CTRL_RISK="HIGH"
                 CTRL_ADVICE="Set \"PermitEmptyPasswords no\"." ;;
        SSH-004) CTRL_MODULE="ssh";      CTRL_TITLE="X11 forwarding";                   CTRL_RISK="LOW"
                 CTRL_ADVICE="Set \"X11Forwarding no\" unless graphical forwarding is needed." ;;
        FW-001)  CTRL_MODULE="firewall"; CTRL_TITLE="Firewall active";                  CTRL_RISK="HIGH"
                 CTRL_ADVICE="Allow SSH first, then enable the firewall (for example with UFW)." ;;
        *)       CTRL_MODULE="unknown";  CTRL_TITLE="$1";                               CTRL_RISK="INFO"
                 CTRL_ADVICE="" ;;     # a control missing from this table
    esac
}

# root_path PATH
# Turns "/etc/passwd" into "<root>/etc/passwd". Normally <root> is "/" so nothing
# changes. With the --root option (tests) the audit reads a fake folder instead.
root_path() {
    # "${ROOT_PREFIX%/}" removes a trailing slash (so "/" becomes "")
    # "${1#/}" removes the leading slash of the wanted path
    printf '%s/%s' "${ROOT_PREFIX%/}" "${1#/}"
}

# mode_is_at_most MODE MAX
# Succeeds when MODE gives NO permission that MAX does not already give.
# Examples: "mode_is_at_most 600 640" succeeds, "mode_is_at_most 644 640" fails.
# Permission digits are bit flags (4 = read, 2 = write, 1 = execute).
mode_is_at_most() {
    local mode max i m x            # "local" = these variables live only inside this function
    mode=$(printf '%04d' "$1")      # pad to 4 digits: 640 becomes 0640 (first digit = special bits)
    max=$(printf '%04d' "$2")       # same padding for the limit
    for i in 0 1 2 3; do            # compare the 4 digits one by one
        m=${mode:$i:1}              # digit number i of the real mode
        x=${max:$i:1}               # digit number i of the allowed limit
        # (m & ~x) keeps only the bits that are in m but NOT in x. If any is left, too open.
        if (( (m & ~x) != 0 )); then
            return 1                # 1 = failure = "more open than allowed"
        fi
    done
    return 0                        # 0 = success = "as strict or stricter"
}

# record_result ID STATUS FINDING [EVIDENCE]
# Saves one result, then prints one line on screen. EVIDENCE is optional.
record_result() {
    load_control_info "$1"                      # fill CTRL_MODULE, CTRL_TITLE, CTRL_RISK, CTRL_ADVICE
    RESULT_IDS+=("$1")                          # += adds an item at the end of a list
    RESULT_MODULES+=("$CTRL_MODULE")
    RESULT_TITLES+=("$CTRL_TITLE")
    RESULT_STATUSES+=("$2")
    RESULT_RISKS+=("$CTRL_RISK")
    RESULT_FINDINGS+=("$3")
    RESULT_RECOMMENDATIONS+=("$CTRL_ADVICE")
    RESULT_EVIDENCES+=("${4:-}")                # ${4:-} = the 4th argument, or empty if missing
    # Screen line. %-8s = text padded to 8 characters so the columns line up.
    printf '  %-8s %-13s %s: %s\n' "$1" "$2" "$CTRL_TITLE" "$3"
}

# count_results: counts the statuses and sets COUNT_OK, COUNT_WARN, COUNT_UNV
count_results() {
    local s
    COUNT_OK=0; COUNT_WARN=0; COUNT_UNV=0       # start the three counters at zero
    for s in "${RESULT_STATUSES[@]:-}"; do      # every remembered status
        case "$s" in
            OK)           COUNT_OK=$((COUNT_OK + 1)) ;;
            WARN)         COUNT_WARN=$((COUNT_WARN + 1)) ;;
            UNVERIFIABLE) COUNT_UNV=$((COUNT_UNV + 1)) ;;
        esac
    done
}

# print_summary: prints the final counts
print_summary() {
    count_results                               # compute the counters
    echo
    echo "Summary: ${#RESULT_IDS[@]} controls checked"   # ${#LIST[@]} = number of items
    echo "  OK:           ${COUNT_OK}"
    echo "  WARN:         ${COUNT_WARN}"
    echo "  UNVERIFIABLE: ${COUNT_UNV}"
}

# json_escape TEXT
# Makes a text safe to put between double quotes in JSON.
json_escape() {
    local s="$1" i c hex
    s=${s//\\/\\\\}
    s=${s//\"/\\\"}
    for ((i=1; i<32; i++)); do
        printf -v hex '%02x' "$i"
        printf -v c '%b' "\\x$hex"
        s=${s//"$c"/\\u00$hex}
    done
    printf '%s' "$s"
}

# write_json_report FILE
# Writes the whole audit into FILE as JSON. It uses these variables when set
# by linuxguard.sh: LINUXGUARD_VERSION, REPORT_HOST, REPORT_SYSTEM, REPORT_PRIVILEGES.
write_json_report() {
    local file="$1" i n="${#RESULT_IDS[@]}" comma
    count_results                                   # make sure the counters are fresh
    {                                               # everything printed inside { } goes to the file
        echo '{'
        echo '  "tool": "LinuxGuard",'
        echo "  \"version\": \"$(json_escape "${LINUXGUARD_VERSION:-}")\","
        echo "  \"generated_at\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\","     # UTC date, ISO 8601
        echo "  \"host\": \"$(json_escape "${REPORT_HOST:-}")\","
        echo "  \"system\": \"$(json_escape "${REPORT_SYSTEM:-}")\","
        echo "  \"privileges\": \"$(json_escape "${REPORT_PRIVILEGES:-}")\","
        echo "  \"summary\": { \"ok\": ${COUNT_OK}, \"warn\": ${COUNT_WARN}, \"unverifiable\": ${COUNT_UNV} },"
        echo '  "controls": ['
        for ((i = 0; i < n; i++)); do               # i goes 0, 1, 2 ... n-1
            comma=","                               # JSON needs a comma between items...
            if [ "$i" -eq $((n - 1)) ]; then comma=""; fi   # ...but not after the last one
            echo '    {'
            echo "      \"id\": \"$(json_escape "${RESULT_IDS[$i]}")\","
            echo "      \"module\": \"$(json_escape "${RESULT_MODULES[$i]}")\","
            echo "      \"title\": \"$(json_escape "${RESULT_TITLES[$i]}")\","
            echo "      \"status\": \"$(json_escape "${RESULT_STATUSES[$i]}")\","
            echo "      \"risk\": \"$(json_escape "${RESULT_RISKS[$i]}")\","
            echo "      \"finding\": \"$(json_escape "${RESULT_FINDINGS[$i]}")\","
            echo "      \"recommendation\": \"$(json_escape "${RESULT_RECOMMENDATIONS[$i]}")\","
            echo "      \"evidence\": \"$(json_escape "${RESULT_EVIDENCES[$i]}")\""
            echo "    }${comma}"
        done
        echo '  ]'
        echo '}'
    } > "$file"                                     # create or replace the report file
}