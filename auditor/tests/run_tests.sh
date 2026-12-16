#!/usr/bin/env bash
# =============================================================================
# FILE: auditor/tests/run_tests.sh
#
# WHAT THIS FILE CONTAINS (in plain English):
#   The automatic test of LinuxGuard. It builds three FAKE Linux systems in a
#   temporary folder:
#     - "clean"  : a well configured system        -> every control should be OK
#     - "risky"  : a badly configured system       -> controls should be WARN
#     - "empty"  : a system with no config files   -> controls should be UNVERIFIABLE
#   It runs the auditor on each one (with the --root option) and compares the
#   real answers with the expected answers. It also checks that:
#     - the program modifies no file (project criterion),
#     - the JSON report is valid and has 12 controls.
#   The network and firewall controls use real commands (ss, ufw), so the test
#   puts FAKE versions of those commands first in the PATH.
#   Run it with:   bash auditor/tests/run_tests.sh
#   It prints PASS or FAIL for each check, and exits with an error if any failed.
# =============================================================================

set -u                                            # error if a variable is used before being set

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # folder of this test file
AUDITOR="${HERE}/../linuxguard.sh"                # the program we are testing

TMP="$(mktemp -d)"                                # create a private temporary folder
trap 'rm -rf "$TMP"' EXIT                         # delete it automatically when the test ends

PASS=0                                            # counter of successful checks
FAIL=0                                            # counter of failed checks

# check NAME EXPECTED ACTUAL : compares two values and prints PASS or FAIL
check() {
    if [ "$2" = "$3" ]; then
        echo "PASS: $1"                           # same value: success
        PASS=$((PASS + 1))                        # add one to the success counter
    else
        echo "FAIL: $1 (expected '$2', got '$3')" # different value: show both
        FAIL=$((FAIL + 1))                        # add one to the failure counter
    fi
}

# status_of ID REPORT : prints the status of control ID found in a JSON report
status_of() {
    # awk: when the line holds our id, remember it; then print the next "status" line
    # tr -d removes the quotes and the comma; the last "tr" removes spaces
    awk -v id="\"$1\"" '
        index($0, "\"id\": " id) { found = 1 }
        found && /"status"/ { print $2; exit }
    ' "$2" | tr -d '",'
}

# ---- 1. fake commands ----------------------------------------------------------
# A fake "ss" that prints a fixed list of listening ports (same format as the real one)
mkdir -p "$TMP/bin-clean" "$TMP/bin-risky"        # one folder of fake commands per scenario
# The fake ss for the clean system: only SSH (port 22) listens on all interfaces
printf '#!/bin/sh\necho "tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:((\\"sshd\\",pid=812,fd=3))"\n' > "$TMP/bin-clean/ss"
# The fake ss for the risky system: SSH and an extra web server on port 8080
printf '#!/bin/sh\necho "tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:((\\"sshd\\",pid=812,fd=3))"\necho "tcp LISTEN 0 5 0.0.0.0:8080 0.0.0.0:* users:((\\"python3\\",pid=900,fd=4))"\n' > "$TMP/bin-risky/ss"
# A fake ufw: active and denying incoming traffic (clean) / inactive (risky)
printf '#!/bin/sh\necho "Status: active"\necho "Default: deny (incoming), allow (outgoing)"\n' > "$TMP/bin-clean/ufw"
printf '#!/bin/sh\necho "Status: inactive"\n' > "$TMP/bin-risky/ufw"
chmod +x "$TMP"/bin-*/*                           # make the fake commands runnable

# ---- 2. fake systems -----------------------------------------------------------
# CLEAN system
C="$TMP/clean"                                    # folder that plays the role of "/"
mkdir -p "$C/etc/ssh/sshd_config.d"               # fake /etc/ssh/sshd_config.d
printf 'PRETTY_NAME="Fake Ubuntu"\n' > "$C/etc/os-release"
printf 'root:x:0:0:root:/root:/bin/bash\nadmin:x:1000:1000::/home/admin:/bin/bash\n' > "$C/etc/passwd"
printf 'root:!:19000:0:99999:7:::\n' > "$C/etc/shadow"
chmod 640 "$C/etc/shadow"                         # safe permissions
chmod 644 "$C/etc/passwd"                         # safe permissions for passwd
printf 'root ALL=(ALL:ALL) ALL\n' > "$C/etc/sudoers"   # fake sudoers file
chmod 440 "$C/etc/sudoers"                        # safe permissions for sudoers
mkdir -p "$C/usr/bin"                             # a SUID file that is STANDARD (the passwd program)
printf 'x' > "$C/usr/bin/passwd"; chmod 4755 "$C/usr/bin/passwd"
printf 'PermitRootLogin no\nPasswordAuthentication no\nX11Forwarding no\n' > "$C/etc/ssh/sshd_config"

# RISKY system
R="$TMP/risky"
mkdir -p "$R/etc/ssh/sshd_config.d"
printf 'PRETTY_NAME="Fake Ubuntu"\n' > "$R/etc/os-release"
# a second account with UID 0 (a backdoor)
printf 'root:x:0:0:root:/root:/bin/bash\nbackdoor:x:0:0::/root:/bin/bash\n' > "$R/etc/passwd"
printf 'root:!:19000:0:99999:7:::\n' > "$R/etc/shadow"
chmod 644 "$R/etc/shadow"                         # too open: everybody can read it
chmod 666 "$R/etc/passwd"                         # too open: everybody can modify the account list
printf 'root ALL=(ALL:ALL) ALL\n' > "$R/etc/sudoers"
chmod 666 "$R/etc/sudoers"                        # too open: everybody can modify sudo rules
mkdir -p "$R/usr/local/bin"                       # a SUID file that is NOT standard (a hidden root shell)
printf 'x' > "$R/usr/local/bin/rootshell"; chmod 4755 "$R/usr/local/bin/rootshell"
# The main file says "no", but the file in sshd_config.d is read FIRST and says YES.
# PasswordAuthentication is not written anywhere, so the default (yes) applies.
printf 'PermitRootLogin no\nX11Forwarding no\n' > "$R/etc/ssh/sshd_config"
printf 'permitrootlogin YES\nPermitEmptyPasswords yes\nX11Forwarding yes\n' > "$R/etc/ssh/sshd_config.d/99-test.conf"

# EMPTY system: only the folder exists, no configuration files at all
E="$TMP/empty"
mkdir -p "$E/etc"

# ---- 3. what the firewall control should answer --------------------------------
# FW-001 and NET-002 need root. As a normal user they must say UNVERIFIABLE.
if [ "$(id -u)" -eq 0 ]; then
    FW_CLEAN="OK"; FW_RISKY="WARN"                # we are root: the fake ufw is really read
    NET2="OK"                                     # NET-002 can read process names as root
else
    FW_CLEAN="UNVERIFIABLE"; FW_RISKY="UNVERIFIABLE"   # not root: cannot read the firewall state
    NET2="UNVERIFIABLE"                           # not root: process names are hidden
fi

# ---- 4. take a "photo" of the fake systems before the audit --------------------
# snapshot DIR : prints every file with its permissions and content fingerprint
snapshot() {
    # find lists files; stat gives name, permissions and size; sha256sum fingerprints content
    (cd "$1" && find . -type f | sort | while read -r f; do
        echo "$f $(stat -c '%a' "$f") $(sha256sum < "$f")"
    done)
}
BEFORE="$(snapshot "$R")"                         # photo of the risky system before the audit

# ---- 5. run the auditor on each fake system ------------------------------------
# PATH="folder:$PATH" puts our fake commands first, so the program finds them first
PATH="$TMP/bin-clean:$PATH" "$AUDITOR" --root "$C" --output "$TMP/out-clean" > "$TMP/screen-clean.txt" 2>&1
PATH="$TMP/bin-risky:$PATH" "$AUDITOR" --root "$R" --output "$TMP/out-risky" > "$TMP/screen-risky.txt" 2>&1
"$AUDITOR" --root "$E" --output "$TMP/out-empty" > "$TMP/screen-empty.txt" 2>&1

# ---- 6. compare real answers with expected answers -----------------------------
RC="$TMP/out-clean/report.json"                   # shortcuts to the three reports
RR="$TMP/out-risky/report.json"
RE="$TMP/out-empty/report.json"

echo "--- clean system: everything should be OK"
for id in USR-001 USR-002 USR-003 USR-004 USR-005 SSH-001 SSH-002 SSH-003 SSH-004 NET-001; do
    check "clean $id" "OK" "$(status_of "$id" "$RC")"
done
check "clean FW-001" "$FW_CLEAN" "$(status_of FW-001 "$RC")"
check "clean NET-002" "$NET2" "$(status_of NET-002 "$RC")"

echo "--- risky system: problems should be WARN"
for id in USR-001 USR-002 USR-003 USR-004 USR-005 SSH-001 SSH-002 SSH-003 SSH-004 NET-001; do
    check "risky $id" "WARN" "$(status_of "$id" "$RR")"
done
check "risky FW-001" "$FW_RISKY" "$(status_of FW-001 "$RR")"
check "risky NET-002 (information only, never WARN)" "$NET2" "$(status_of NET-002 "$RR")"

echo "--- empty system: checks that cannot be done should be UNVERIFIABLE"
for id in USR-001 USR-002 USR-003 USR-004 USR-005 SSH-001 SSH-002 SSH-003 SSH-004; do
    check "empty $id" "UNVERIFIABLE" "$(status_of "$id" "$RE")"
done

echo "--- read-only rule and report format"
AFTER="$(snapshot "$R")"                          # photo of the risky system after the audit
check "audit modified no file" "$BEFORE" "$AFTER" # both photos must be identical
check "report has 12 controls" "12" "$(grep -c '"id":' "$RR")"
if command -v python3 >/dev/null 2>&1; then       # only if python3 is installed
    # python's json module refuses invalid JSON, so a success means the file is valid
    python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$RR" 2>/dev/null
    check "report is valid JSON" "0" "$?"         # $? = exit code of the previous command
else
    echo "SKIP: python3 not installed, JSON validity not tested"
fi

# ---- 7. final result -----------------------------------------------------------
echo
echo "Result: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]                                 # exit code 0 only when nothing failed