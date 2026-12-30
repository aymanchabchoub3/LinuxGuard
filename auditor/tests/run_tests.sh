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

set -u
set -o pipefail                                            # error if a variable is used before being set

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # folder of this test file
AUDITOR="${HERE}/../linuxguard.sh"                # the program we are testing

TMP="$(mktemp -d)" || exit 1                                # create a private temporary folder
trap 'rm -rf "$TMP"' EXIT                         # delete it automatically when the test ends

command -v python3 >/dev/null || { echo "python3 required for tests" >&2; exit 1; }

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
printf 'PRETTY_NAME="Fake Ubuntu"\nVERSION="99.99"\n' > "$C/etc/os-release"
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
PATH="$TMP/bin-clean:$PATH" "$AUDITOR" --root "$E" --output "$TMP/out-empty" > "$TMP/screen-empty.txt" 2>&1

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


field_of() {
    python3 - "$1" "$2" "$3" <<'PY'
import json, sys
control, field, path = sys.argv[1:]
with open(path) as f:
    data = json.load(f)
print(next(c[field] for c in data["controls"] if c["id"] == control))
PY
}
check_contains() {
    if [[ "$3" == *"$2"* ]]; then
        check "$1" found found
    else
        check "$1" found "missing: $2"
    fi
}
run_fixture() {
    local mock="$1" fixture="$2" dest="$3"
    if ! PATH="$mock:$TMP/bin-clean:$PATH" "$AUDITOR" --root "$fixture" --output "$dest" > "$dest.log" 2>&1; then
        cat "$dest.log" >&2
        exit 1
    fi
}

echo "--- regression: version"
check "correct LinuxGuard version" "0.4.0" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$RC")"

echo "--- regression: address classification"
mkdir -p "$TMP/bin-network"
cat > "$TMP/bin-network/ss" <<'MOCK'
#!/bin/sh
cat <<'DATA'
tcp LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=100,fd=3))
tcp LISTEN 0 128 127.0.0.1:631 0.0.0.0:* users:(("cupsd",pid=101,fd=3))
tcp LISTEN 0 128 [::1]:5432 [::]:* users:(("postgres",pid=102,fd=3))
udp UNCONN 0 0 224.0.0.251:5353 0.0.0.0:* users:(("avahi",pid=103,fd=3))
udp UNCONN 0 0 [ff02::fb]:5353 [::]:* users:(("mdns",pid=104,fd=3))
tcp LISTEN 0 128 192.168.1.10:8080 0.0.0.0:* users:(("python3",pid=105,fd=3))
DATA
MOCK
chmod +x "$TMP/bin-network/ss"
run_fixture "$TMP/bin-network" "$C" "$TMP/out-network"
RN="$TMP/out-network/report.json"
if [ "$(id -u)" -eq 0 ]; then
    finding=$(field_of NET-002 finding "$RN")
    for expected in "sshd tcp/22 (all interfaces)" "cupsd tcp/631 (local only)" "postgres tcp/5432 (local only)" "avahi udp/5353 (multicast)" "mdns udp/5353 (multicast)" "python3 tcp/8080 (specific interface)"; do
        check_contains "$expected" "$expected" "$finding"
    done
else
    for scope in wildcard loopback ipv6-loopback multicast ipv6-multicast specific; do
        check "$scope restricted without root" UNVERIFIABLE "$(status_of NET-002 "$RN")"
    done
fi

echo "--- regression: SUID incomplete"
mkdir -p "$TMP/bin-incomplete"
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin-incomplete/find"
chmod +x "$TMP/bin-incomplete/find"
run_fixture "$TMP/bin-incomplete" "$C" "$TMP/out-incomplete"
RI="$TMP/out-incomplete/report.json"
check "incomplete SUID status" UNVERIFIABLE "$(status_of USR-005 "$RI")"
check_contains "incomplete SUID finding" "SUID scan incomplete" "$(field_of USR-005 finding "$RI")"
check_contains "incomplete SUID evidence" "1 incomplete folder scan(s)" "$(field_of USR-005 evidence "$RI")"

echo "--- regression: SSH values"
S="$TMP/ssh-validation"
mkdir -p "$S/etc/ssh"
printf '%s\n' 'pErMiTrOoTlOgIn NO' 'PasswordAuthentication invalid' 'X11Forwarding NO' > "$S/etc/ssh/sshd_config"
run_fixture "$TMP/bin-clean" "$S" "$TMP/out-ssh"
RS="$TMP/out-ssh/report.json"
check "SSH mixed case" OK "$(status_of SSH-001 "$RS")"
check "SSH invalid value" UNVERIFIABLE "$(status_of SSH-002 "$RS")"
check "SSH uppercase value" OK "$(status_of SSH-004 "$RS")"

echo "--- regression: report history"
H="$TMP/history"
mkdir -p "$H"
(cd "$H" && PATH="$TMP/bin-clean:$PATH" "$AUDITOR" --root "$C" > "$TMP/history-first.txt") || exit 1
first=$(find "$H/output" -name report.json -type f -print -quit)
hash=$(sha256sum < "$first") || exit 1
(cd "$H" && PATH="$TMP/bin-clean:$PATH" "$AUDITOR" --root "$C" > "$TMP/history-second.txt") || exit 1
check "two reports" 2 "$(find "$H/output" -name report.json -type f | wc -l)"
check "first report preserved" "$hash" "$(sha256sum < "$first")"
check "private report" 600 "$(stat -c %a "$first")"
check "private audit directory" 700 "$(stat -c %a "$(dirname "$first")")"
check "valid reports" 2 "$(python3 - "$H" <<'PY'
import json, pathlib, sys
print(sum(len(json.loads(p.read_text())["controls"]) == 12 for p in pathlib.Path(sys.argv[1]).glob("output/*/report.json")))
PY
)"

echo "--- regression: network failure and empty inventory"
for scenario in failure empty; do
    mock="$TMP/bin-$scenario"
    mkdir -p "$mock"
    if [ "$scenario" = failure ]; then
        printf '#!/bin/sh\nexit 1\n' > "$mock/ss"
        expected=UNVERIFIABLE
    else
        printf '#!/bin/sh\nexit 0\n' > "$mock/ss"
        expected=OK
    fi
    chmod +x "$mock/ss"
    run_fixture "$mock" "$C" "$TMP/out-$scenario"
    report="$TMP/out-$scenario/report.json"
    check "NET-001 $scenario" "$expected" "$(status_of NET-001 "$report")"
    if [ "$scenario" = failure ]; then
        check_contains "NET-001 error evidence" "ss -H -tuln failed" "$(field_of NET-001 evidence "$report")"
    else
        check_contains "NET-001 empty finding" "only expected ports (none)" "$(field_of NET-001 finding "$report")"
    fi
    if [ "$(id -u)" -eq 0 ]; then
        check "NET-002 $scenario" "$expected" "$(status_of NET-002 "$report")"
        if [ "$scenario" = failure ]; then
            check_contains "NET-002 error evidence" "ss -H -tulnp failed" "$(field_of NET-002 evidence "$report")"
        else
            check "NET-002 empty finding" "no listening service" "$(field_of NET-002 finding "$report")"
        fi
    else
        check "NET-002 restricted" UNVERIFIABLE "$(status_of NET-002 "$report")"
        check_contains "NET-002 privilege evidence" "ss -p needs root" "$(field_of NET-002 evidence "$report")"
    fi
done

echo "--- regression: firewall failure"
mkdir -p "$TMP/bin-firewall-failure"
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin-firewall-failure/ufw"
chmod +x "$TMP/bin-firewall-failure/ufw"
run_fixture "$TMP/bin-firewall-failure" "$C" "$TMP/out-firewall-failure"
check "firewall failure not treated as configuration result" UNVERIFIABLE "$(status_of FW-001 "$TMP/out-firewall-failure/report.json")"

# Export only intentionally requested, clearly labelled fixture reports.
if [ -n "${LINUXGUARD_EXPORT_EXAMPLES:-}" ] && [ "$FAIL" -eq 0 ]; then
    python3 - "$RC" "$RR" "$LINUXGUARD_EXPORT_EXAMPLES" <<'PYEX'
import json, pathlib, sys
dest = pathlib.Path(sys.argv[3])
dest.mkdir(parents=True, exist_ok=True)
for name, path in zip(("clean", "risky"), sys.argv[1:3]):
    data = json.loads(pathlib.Path(path).read_text())
    data["host"] = "fixture-" + name
    data["system"] = "Simulated test fixture (not a real VM)"
    data["privileges"] = "simulated privilege branch" if data["privileges"] == "root" else "fixture normal user"
    (dest / ("fixture-" + name + ".json")).write_text(json.dumps(data, indent=2) + "\n")
PYEX
fi

echo
echo "Result: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]
