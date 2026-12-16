#!/usr/bin/env bash

#   The SSH audit module (feature F3 of the project). SSH is the service that
#   lets people log in to the machine remotely, so a weak SSH setup is risky.
#   This file contains:
#     - get_ssh_value : a helper that finds the value of one SSH setting by
#                       reading the SSH configuration files (read-only).
#     - check_ssh     : a generic check used by all four SSH controls.
#     - run_ssh_module: runs the four controls:
#         SSH-001  root login over SSH         (risk HIGH)
#         SSH-002  password authentication      (risk MEDIUM)
#         SSH-003  empty passwords allowed      (risk HIGH)
#         SSH-004  X11 forwarding               (risk LOW)
#   It only READS the configuration. It never changes it.
#   It is loaded by linuxguard.sh.
# =============================================================================

# get_ssh_value DIRECTIVE DEFAULT
# Prints the value of a setting (example: PermitRootLogin -> no).
# Rule from the catalog: files in sshd_config.d are read first, then
# sshd_config, and the FIRST value found wins. If nobody sets it, the DEFAULT
# is used. Returns 1 (failure) if no configuration file could be read at all.

# Cached effective SSH configuration.
SSH_EFFECTIVE_CONFIG=""
SSH_CONFIG_SOURCE=""

# Load the effective configuration using OpenSSH itself.
# This command does not start or modify the SSH service.
load_ssh_config() {
    SSH_EFFECTIVE_CONFIG=""
    SSH_CONFIG_SOURCE=""

    # Keep fixture audits isolated from the host system.
    if [ -n "${ROOT_PREFIX%/}" ]; then
        SSH_CONFIG_SOURCE="fixture"
        return 0
    fi

    if [ ! -x /usr/sbin/sshd ]; then
        SSH_CONFIG_SOURCE="unavailable"
        return 1
    fi

    if SSH_EFFECTIVE_CONFIG=$(/usr/sbin/sshd -T 2>/dev/null) &&
       [ -n "$SSH_EFFECTIVE_CONFIG" ]; then
        SSH_CONFIG_SOURCE="sshd -T"
        return 0
    fi

    SSH_CONFIG_SOURCE="unavailable"
    return 1
}

get_ssh_value() {
    local directive="$1" default="$2"    # the two arguments given to the function
    local main dir f value found=0       # found=0 means "no readable file yet"

    # Use OpenSSH's effective configuration on real systems.
    if [ "$SSH_CONFIG_SOURCE" = "sshd -T" ]; then
        value=$(printf '%s\n' "$SSH_EFFECTIVE_CONFIG" |
            awk -v key="$directive" '
                BEGIN { key = tolower(key) }
                tolower($1) == key {
                    print tolower($2)
                    exit
                }
            ')

        [ -n "$value" ] || return 1
        printf '%s\n' "$value"
        return 0
    fi

    # Do not guess effective settings when native evaluation fails.
    if [ "$SSH_CONFIG_SOURCE" != "fixture" ]; then
        return 1
    fi

    main="${ROOT_PREFIX%/}/etc/ssh/sshd_config"      # main configuration file
    dir="${ROOT_PREFIX%/}/etc/ssh/sshd_config.d"     # folder with extra .conf files

    # Loop over: every .conf file in the folder (alphabetical), then the main file
    for f in "$dir"/*.conf "$main"; do
        [ -r "$f" ] || continue          # skip files that do not exist or are unreadable
        found=1                          # at least one file could be read

        # awk reads the file line by line:
        #  - lines starting with # are comments: skip them
        #  - if the first word (the setting name) equals our directive,
        #    print the second word (its value) in lowercase, then stop
        # tolower() makes the comparison case-insensitive (SSH ignores case here)
        value=$(awk -v key="$directive" '
            BEGIN { key = tolower(key) }
            /^[[:space:]]*#/ { next }
            tolower($1) == key { print tolower($2); exit }
        ' "$f")

        if [ -n "$value" ]; then         # -n = "the text is not empty": we found it
            echo "$value"                # print it
            return 0                     # first value wins, so stop here
        fi
    done

    if [ "$found" -eq 0 ]; then          # no file was readable: we cannot conclude
        return 1
    fi
    echo "$default"                      # files exist but do not set it: use the default
}

# check_ssh ID DIRECTIVE DEFAULT BAD_VALUE
# Looks up the DIRECTIVE. If its value equals BAD_VALUE the result is WARN,
# otherwise OK. If the config cannot be read, the result is UNVERIFIABLE.
# The title, the risk and the advice come from the control table in common.sh.

check_ssh() {
    local id="$1" directive="$2" default="$3" bad="$4"
    local value evidence

    if ! value=$(get_ssh_value "$directive" "$default"); then
        record_result "$id" "UNVERIFIABLE" \
            "cannot evaluate the effective SSH configuration" \
            "source=${SSH_CONFIG_SOURCE}; check permissions and SSH configuration"
        return
    fi

    evidence="$directive=$value; source=${SSH_CONFIG_SOURCE}"

    if [ "$SSH_CONFIG_SOURCE" = "sshd -T" ]; then
        evidence+="; scope=global configuration"
    fi

    # Validate the setting before assigning a status.
    case "$directive:$value" in
        PermitRootLogin:yes|\
        PermitRootLogin:no|\
        PermitRootLogin:prohibit-password|\
        PermitRootLogin:without-password|\
        PermitRootLogin:forced-commands-only|\
        PasswordAuthentication:yes|\
        PasswordAuthentication:no|\
        PermitEmptyPasswords:yes|\
        PermitEmptyPasswords:no|\
        X11Forwarding:yes|\
        X11Forwarding:no)
            ;;
        *)
            record_result "$id" "UNVERIFIABLE" \
                "$directive has an unexpected value '$value'" \
                "$evidence"
            return
            ;;
    esac

    if [ "$value" = "$bad" ]; then
        record_result "$id" "WARN" \
            "$directive is '$value'" "$evidence"
    else
        record_result "$id" "OK" \
            "$directive is '$value'" "$evidence"
    fi
}


# run_ssh_module: runs the four SSH controls of the catalog

run_ssh_module() {
    # Load configuration once before running the controls.
    load_ssh_config || true

    check_ssh "SSH-001" "PermitRootLogin"        "prohibit-password" "yes"
    check_ssh "SSH-002" "PasswordAuthentication" "yes"               "yes"
    check_ssh "SSH-003" "PermitEmptyPasswords"   "no"                "yes"
    check_ssh "SSH-004" "X11Forwarding"          "no"                "yes"
}
