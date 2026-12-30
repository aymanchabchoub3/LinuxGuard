#!/usr/bin/env bash
EXPECTED_PORTS="22"

check_net_001() {
    local raw listeners port unexpected="" p
    if ! command -v ss >/dev/null 2>&1; then
        record_result "NET-001" "UNVERIFIABLE" "the ss command is not installed"
        return
    fi
    if ! raw=$(ss -H -tuln 2>/dev/null); then
        record_result "NET-001" "UNVERIFIABLE" "cannot retrieve listening ports" "ss -H -tuln failed"
        return
    fi
    if ! listeners=$(printf '%s\n' "$raw" | awk '
        NF==0 {next}
        NF<5 {exit 1}
        $5 ~ /^(0\.0\.0\.0|\*|\[::\]|::):[0-9]+$/ {
            port=$5; sub(/.*:/,"",port); print $1 "/" port
        }' | sort -u); then
        record_result "NET-001" "UNVERIFIABLE" "cannot analyze listening ports"
        return
    fi
    for p in $listeners; do
        port="${p#*/}"
        case " $EXPECTED_PORTS " in
            *" $port "*) ;;
            *) unexpected+=" $p" ;;
        esac
    done
    if [ -z "$unexpected" ]; then
        record_result "NET-001" "OK" "only expected ports (${listeners:-none})" "listeners: ${listeners:-none}"
    else
        record_result "NET-001" "WARN" "unexpected port(s):$unexpected" "listeners: $listeners"
    fi
}

check_net_002() {
    local raw list services
    if ! command -v ss >/dev/null 2>&1; then
        record_result "NET-002" "UNVERIFIABLE" "the ss command is not installed"
        return
    fi
    if [ "$(id -u)" -ne 0 ]; then
        record_result "NET-002" "UNVERIFIABLE" "process names cannot be read without root" "ss -p needs root; the audit ran as a normal user"
        return
    fi
    if ! raw=$(ss -H -tulnp 2>/dev/null); then
        record_result "NET-002" "UNVERIFIABLE" "cannot retrieve listening services" "ss -H -tulnp failed"
        return
    fi
    if ! list=$(printf '%s\n' "$raw" | awk '
        NF==0 {next}
        NF<5 {exit 1}
        {
            name="unknown"
            if (match($0,/\(\("[^"]+"/)) name=substr($0,RSTART+3,RLENGTH-4)
            addr=$5; port=addr; sub(/.*:/,"",port)
            ip=addr; sub(/:[0-9]+$/,"",ip); gsub(/\[|\]/,"",ip); sub(/%.*/,"",ip); ip=tolower(ip)
            if (ip=="0.0.0.0" || ip=="*" || ip=="::") scope="all interfaces"
            else if (ip ~ /^127\./ || ip=="::1") scope="local only"
            else if (ip ~ /^(22[4-9]|23[0-9])\./ || ip ~ /^ff[0-9a-f][0-9a-f]:/) scope="multicast"
            else scope="specific interface"
            print name " " $1 "/" port " (" scope ")"
        }' | sort -u); then
        record_result "NET-002" "UNVERIFIABLE" "cannot analyze listening services"
        return
    fi
    if [ -z "$list" ]; then
        record_result "NET-002" "OK" "no listening service" "ss -tulnp (root)"
    elif services=$(printf '%s\n' "$list" | paste -sd, - | sed 's/,/, /g'); then
        record_result "NET-002" "OK" "$services" "ss -tulnp (root)"
    else
        record_result "NET-002" "UNVERIFIABLE" "cannot format listening services"
    fi
}
run_network_module() {
    check_net_001
    check_net_002
}
