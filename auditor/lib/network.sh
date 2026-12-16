#!/usr/bin/env bash

#   A "listening port" is a door a program keeps open, waiting for connections.
#   A port listening on ALL network interfaces (written 0.0.0.0, * or [::])
#   can be reached from other machines, so every extra open door is a risk.
#   This file contains control NET-001: it lists the ports open to everybody
#   and warns about any port other than SSH (port 22).
#   Control NET-002 (information only) lists WHICH program listens on each port.
#   Program names can only be read as root, otherwise the result is UNVERIFIABLE.
#   It uses the command "ss" (socket statistics) which only READS information.
#   It is loaded by linuxguard.sh.
# =============================================================================

# Ports we consider normal. Here only SSH (22). You can add more later.
EXPECTED_PORTS="22"

check_net_001() {
    local listeners port unexpected p     # variables used only inside this function

    # Is the command "ss" installed? "command -v" prints its location if it exists.
    if ! command -v ss >/dev/null 2>&1; then
        record_result "NET-001" "UNVERIFIABLE" "the ss command is not installed"
        return                            # leave the function now
    fi

    # ss options: -t TCP, -u UDP, -l only listening, -n show numbers (no names),
    # -H no header line. Each output line has the local address in column 5,
    # for example "0.0.0.0:8080" or "127.0.0.1:631".
    # awk keeps only addresses that mean "all interfaces", then prints
    # "protocol/port" (example: tcp/8080). sort -u removes duplicates.
    listeners=$(ss -H -tuln 2>/dev/null | awk '
        $5 ~ /^(0\.0\.0\.0|\*|\[::\]):[0-9]+$/ {
            port = $5
            sub(/.*:/, "", port)          # keep only what follows the last ":" = the port
            print $1 "/" port             # $1 is the protocol (tcp or udp)
        }' | sort -u)

    unexpected=""                         # will collect the ports we did not expect
    for p in $listeners; do               # go through every "protocol/port" found
        port="${p#*/}"                    # remove everything up to "/" : keep the port number
        # Is this port in the expected list? We add spaces around to match whole numbers
        case " $EXPECTED_PORTS " in
            *" $port "*) ;;               # expected: do nothing
            *) unexpected="$unexpected $p" ;;   # unexpected: add it to the list
        esac
    done

    if [ -z "$unexpected" ]; then         # nothing unexpected found
        record_result "NET-001" "OK" "only expected ports (${listeners:-none})" "listeners: ${listeners:-none}"
    else
        record_result "NET-001" "WARN" "unexpected port(s):${unexpected}" "listeners: ${listeners}"
    fi
}

# NET-002: which services listen? (information only, it never gives a WARN)
check_net_002() {
    local list services                   # variables used only inside this function

    if ! command -v ss >/dev/null 2>&1; then          # is "ss" installed?
        record_result "NET-002" "UNVERIFIABLE" "the ss command is not installed"
        return                                        # leave the function now
    fi

    # Program names are only visible to root, so a normal user cannot conclude
    if [ "$(id -u)" -ne 0 ]; then
        record_result "NET-002" "UNVERIFIABLE" "process names cannot be read without root" "ss -p needs root; the audit ran as a normal user"
        return
    fi

    # ss -p adds a column such as: users:(("sshd",pid=812,fd=3))
    # awk extracts: the program name, protocol/port, and whether it is reachable
    # from everywhere or only from this machine (addresses starting with 127. or ::1)
    list=$(ss -H -tulnp 2>/dev/null | awk '
        {
            name = "unknown"                                  # default if no name is shown
            if (match($0, /\(\("[^"]+"/)) {                   # find (("name"
                name = substr($0, RSTART + 3, RLENGTH - 4)    # cut out the name between quotes
            }
            addr = $5                                         # local address, example 0.0.0.0:22
            port = addr
            sub(/.*:/, "", port)                              # keep only the port number
            # Extract the IP address without the port
            ip = addr
            sub(/:[0-9]+$/, "", ip)
            gsub(/[\[\]]/, "", ip)
            sub(/%.*/, "", ip)
            ip = tolower(ip)

            # Classify the listening address
            if (ip == "0.0.0.0" || ip == "*" || ip == "::") {
                scope = "all interfaces"
            } else if (ip ~ /^127\./ || ip == "::1") {
                scope = "local only"
            } else if (ip ~ /^(22[4-9]|23[0-9])\./ || ip ~ /^ff[0-9a-f][0-9a-f]:/) {
                scope = "multicast"
            } else {
                scope = "specific interface"
            }   
            print name " " $1 "/" port " (" scope ")"
        }' | sort -u)                                         # sort -u removes duplicates

    if [ -z "$list" ]; then                                   # nothing is listening
        record_result "NET-002" "OK" "no listening service" "ss -tulnp (root)"
    else
        # paste -sd, joins the lines with commas; sed adds a space after each comma
        services=$(printf '%s\n' "$list" | paste -sd, - | sed 's/,/, /g')
        record_result "NET-002" "OK" "${services}" "ss -tulnp (root)"
    fi
}

# run_network_module: runs every network control
run_network_module() {
    check_net_001
    check_net_002
}