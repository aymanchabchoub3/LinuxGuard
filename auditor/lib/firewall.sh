#!/usr/bin/env bash
# =============================================================================
# FILE: auditor/lib/firewall.sh
#
# WHAT THIS FILE CONTAINS (in plain English):
#   The firewall audit module (feature F4 of the project).
#   A firewall is a guard that decides which network connections may enter the
#   machine. Control FW-001 checks that a firewall is ACTIVE and that it blocks
#   incoming connections by default.
#   It looks for these tools, in this order: ufw, firewall-cmd, nft, iptables.
#   Reading the firewall state needs root rights. As a normal user the result
#   is UNVERIFIABLE (the project asks us to say so instead of guessing).
#   Only READ commands are used (status / list). Nothing is ever enabled,
#   disabled or changed.
#   It is loaded by linuxguard.sh.
# =============================================================================

# fw_report STATUS MESSAGE : prints one result line for control FW-001
fw_report() {
    record_result "FW-001" "$1" "$2" "tool=${tool:-none}"   # $1 = status, $2 = message ($tool is set by check_fw_001)
}

check_fw_001() {
    local tool="" t out                  # tool = the firewall tool we will use

    # Look for the first firewall tool that is installed.
    # "command -v" prints the path of a command if it exists.
    for t in ufw firewall-cmd nft iptables; do
        if command -v "$t" >/dev/null 2>&1; then
            tool="$t"                    # remember it
            break                        # stop looking: the first one found wins
        fi
    done

    # No tool at all: there is no supported firewall on this machine
    if [ -z "$tool" ]; then
        fw_report "WARN" "no supported firewall tool found"
        return                           # leave the function now
    fi

    # A tool exists, but reading its state needs root. Without root, we cannot conclude.
    if [ "$(id -u)" -ne 0 ]; then
        fw_report "UNVERIFIABLE" "$tool found but root is needed to read its state"
        return                           # leave the function now
    fi

    # From here we are root. Each tool has its own way to say "I am active".
    case "$tool" in
        ufw)
            if ! out=$(LC_ALL=C ufw status verbose 2>/dev/null); then
                fw_report "UNVERIFIABLE" "cannot inspect ufw"
                return
            fi   # read-only: prints the current state
            # grep -q = quiet test. ^ means "at the start of a line".
            if printf '%s\n' "$out" | grep -q '^Status: active' \
               && printf '%s\n' "$out" | grep -qE '^Default: (deny|reject) \(incoming\)'; then
                fw_report "OK" "ufw is active, incoming traffic denied by default"
            else
                fw_report "WARN" "ufw is not active or does not deny incoming traffic by default"
            fi
            ;;
        firewall-cmd)
            out=$(LC_ALL=C firewall-cmd --state 2>&1) || {
                if printf '%s' "$out" | grep -qi 'not running'; then
                    fw_report "WARN" "firewalld is not running"
                else
                    fw_report "UNVERIFIABLE" "cannot inspect firewalld"
                fi
                return
            }  # prints "running" when active
            if [ "$out" = "running" ]; then
                fw_report "OK" "firewalld is running"
            else
                fw_report "WARN" "firewalld is not running"
            fi
            ;;
        nft)
            if ! out=$(LC_ALL=C nft list ruleset 2>/dev/null); then
                fw_report "UNVERIFIABLE" "cannot inspect nftables"
                return
            fi      # prints all nftables rules
            # A firewall that filters incoming traffic has a chain "hook input"
            if printf '%s\n' "$out" | grep -qE 'hook input.*policy (drop|reject)'; then
                fw_report "OK" "nftables has an input chain with restrictive default policy"
            else
                fw_report "WARN" "no restrictive nftables input-chain default policy detected"
            fi
            ;;
        iptables)
            if ! out=$(LC_ALL=C iptables -S INPUT 2>/dev/null); then
                fw_report "UNVERIFIABLE" "cannot inspect iptables"
                return
            fi     # prints the INPUT rules; first line is the default policy
            # "-P INPUT DROP" means: block incoming traffic by default
            if printf '%s\n' "$out" | grep -qE '^-P INPUT (DROP|REJECT)'; then
                fw_report "OK" "iptables drops incoming traffic by default"
            else
                fw_report "WARN" "iptables accepts incoming traffic by default"
            fi
            ;;
    esac
}

# run_firewall_module: runs every firewall control
run_firewall_module() {
    check_fw_001
}