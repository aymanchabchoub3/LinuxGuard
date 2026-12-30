#!/usr/bin/env bash
# SSH controls: native evaluation on real systems; simplified fixture parser in tests.

SSH_EFFECTIVE_CONFIG=""
SSH_CONFIG_SOURCE=""

load_ssh_config() {
    SSH_EFFECTIVE_CONFIG=""
    SSH_CONFIG_SOURCE="unavailable"
    if [ "$ROOT_PREFIX" != "/" ]; then
        SSH_CONFIG_SOURCE="fixture"
        return 0
    fi
    if [ -x /usr/sbin/sshd ] &&
       SSH_EFFECTIVE_CONFIG=$(/usr/sbin/sshd -T 2>/dev/null) &&
       [ -n "$SSH_EFFECTIVE_CONFIG" ]; then
        SSH_CONFIG_SOURCE="sshd -T"
        return 0
    fi
    return 1
}

get_ssh_value() {
    local directive="$1" default="$2" main dir f value found=0

    if [ "$SSH_CONFIG_SOURCE" = "sshd -T" ]; then
        value=$(printf '%s\n' "$SSH_EFFECTIVE_CONFIG" |
            awk -v key="$directive" 'tolower($1)==tolower(key){print tolower($2); exit}')
        [ -n "$value" ] || return 1
        printf '%s\n' "$value"
        return 0
    fi
    [ "$SSH_CONFIG_SOURCE" = "fixture" ] || return 1
    main="${ROOT_PREFIX%/}/etc/ssh/sshd_config"
    dir="${ROOT_PREFIX%/}/etc/ssh/sshd_config.d"
    for f in "$dir"/*.conf "$main"; do
        [ -e "$f" ] || continue
        [ -r "$f" ] || return 1
        found=1
        value=$(awk -v key="$directive" '
            /^[[:space:]]*#/ {next}
            tolower($1)==tolower(key){print tolower($2); exit}
        ' "$f") || return 1
        if [ -n "$value" ]; then
            printf '%s\n' "$value"
            return 0
        fi
    done
    [ "$found" -eq 1 ] || return 1
    printf '%s\n' "$default"
}

check_ssh() {
    local id="$1" directive="$2" default="$3" bad="$4" value evidence

    if ! value=$(get_ssh_value "$directive" "$default"); then
        record_result "$id" "UNVERIFIABLE" "cannot evaluate the effective SSH configuration" "source=$SSH_CONFIG_SOURCE; check permissions and SSH configuration"
        return
    fi
    evidence="$directive=$value; source=$SSH_CONFIG_SOURCE"
    if [ "$SSH_CONFIG_SOURCE" = "sshd -T" ]; then
        evidence+="; scope=global configuration"
    fi
    case "$directive:$value" in
        PermitRootLogin:yes|PermitRootLogin:no|PermitRootLogin:prohibit-password|PermitRootLogin:without-password|PermitRootLogin:forced-commands-only|PasswordAuthentication:yes|PasswordAuthentication:no|PermitEmptyPasswords:yes|PermitEmptyPasswords:no|X11Forwarding:yes|X11Forwarding:no) ;;
        *)
            record_result "$id" "UNVERIFIABLE" "$directive has an unexpected value '$value'" "$evidence"
            return ;;
    esac
    if [ "$value" = "$bad" ]; then
        record_result "$id" "WARN" "$directive is '$value'" "$evidence"
    else
        record_result "$id" "OK" "$directive is '$value'" "$evidence"
    fi
}

run_ssh_module() {
    load_ssh_config || true
    check_ssh "SSH-001" "PermitRootLogin" "prohibit-password" "yes"
    check_ssh "SSH-002" "PasswordAuthentication" "yes" "yes"
    check_ssh "SSH-003" "PermitEmptyPasswords" "no" "yes"
    check_ssh "SSH-004" "X11Forwarding" "no" "yes"
}
