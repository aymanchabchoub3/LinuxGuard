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
get_ssh_value() {
    local directive="$1" default="$2"    # the two arguments given to the function
    local main dir f value found=0       # found=0 means "no readable file yet"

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
    local value                           # will hold the value found

    # If get_ssh_value fails (returns 1), report UNVERIFIABLE and stop
    if ! value=$(get_ssh_value "$directive" "$default"); then
        record_result "$id" "UNVERIFIABLE" "cannot read the SSH configuration"
        return
    fi

    if [ "$value" = "$bad" ]; then        # the dangerous value was found
        record_result "$id" "WARN" "$directive is '$value'" "$directive=$value"
    else                                  # any other value is acceptable
        record_result "$id" "OK" "$directive is '$value'" "$directive=$value"
    fi
}

# run_ssh_module: runs the four SSH controls of the catalog
run_ssh_module() {
    check_ssh "SSH-001" "PermitRootLogin"        "prohibit-password" "yes"   # root login
    check_ssh "SSH-002" "PasswordAuthentication" "yes"               "yes"   # password login
    check_ssh "SSH-003" "PermitEmptyPasswords"   "no"                "yes"   # empty passwords
    check_ssh "SSH-004" "X11Forwarding"          "no"                "yes"   # graphical forwarding
}