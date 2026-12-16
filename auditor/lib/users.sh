#!/usr/bin/env bash
#   The "Users and sensitive files" audit module (feature F1 of the project).
#   It holds five controls from :
#     - USR-001 : only the account "root" has the user number (UID) 0.
#     - USR-002 : /etc/shadow (password hashes) is not readable by ordinary users.
#     - USR-003 : /etc/passwd (list of accounts) is not writable by ordinary users.
#     - USR-004 : /etc/sudoers (who may become administrator) is protected.
#     - USR-005 : no unexpected SUID file exists. A SUID file runs with the powers of
#                 its owner (often root), so a hidden one is a classic way to gain
#                 root rights. A SUID file is accepted if it is in a short list of
#                 standard files OR if an installed package owns it (dpkg -S).
#   USR-002, USR-003 and USR-004 share one function (check_file_permissions).
#   Every control only READS information. Nothing is changed on the system.

# ---- USR-001: only root has UID 0 -------------------------------------------
check_usr_001() {
    local file extra names            # "local" = these variables live only inside this function

    file="${ROOT_PREFIX%/}/etc/passwd"   # path of the accounts file (respects the root option)

    # -r tests "is the file readable?". The ! means "not".
    if [ ! -r "$file" ]; then
        record_result "USR-001" "UNVERIFIABLE" "cannot read $file"   # we cannot conclude, so we say so
        return                        # leave the function now
    fi

    # Each line of passwd looks like:  name:x:UID:GID:comment:home:shell
    # awk -F: cuts each line at ":" ; $3 is the 3rd piece (the UID) ; $1 is the name.
    # The first awk keeps names whose UID is 0.
    # grep -vx root then removes the line "root" (-v = remove matches, -x = whole line).
    extra=$(awk -F: '$3 == 0 {print $1}' "$file" | grep -vx 'root')

    # -z tests "is the text empty?". Empty means no other account has UID 0.
    if [ -z "$extra" ]; then
        record_result "USR-001" "OK" "only root has UID 0" "UID 0 accounts: root"
    else
        names=$(echo "$extra" | tr '\n' ' ')   # put the names on one line
        names=${names% }                       # remove the space left at the end
        record_result "USR-001" "WARN" "other UID 0 account(s): ${names}" "extra UID 0 accounts: ${names}"
    fi
}

# ---- check_file_permissions ID PATH MAX_MODE ---------------------------------
# Generic check used by USR-002, USR-003 and USR-004.
# OK when the file mode is MAX_MODE or stricter AND the owner is root.
check_file_permissions() {
    local id="$1" logical="$2" max="$3"   # the three arguments given to the function
    local file mode owner                 # variables used only inside this function

    file=$(root_path "$logical")          # real path of the file (respects the root option)

    # -e tests "does the file exist?"
    if [ ! -e "$file" ]; then
        record_result "$id" "UNVERIFIABLE" "$logical does not exist"
        return                            # leave the function now
    fi

    # stat -c '%a' prints the permissions as numbers, for example 640.
    # It only needs access to the folder of the file, not to the file itself.
    mode=$(stat -c '%a' -- "$file" 2>/dev/null)

    if [ -z "$mode" ]; then               # -z = empty: stat gave no answer
        record_result "$id" "UNVERIFIABLE" "cannot inspect $logical"
        return
    fi

    # The owner is only meaningful on a real system. In tests the fake files belong
    # to the test user, so we only check the owner when the root is "/".
    if [ "$ROOT_PREFIX" = "/" ]; then
        owner=$(stat -c '%U' -- "$file")  # %U = name of the owner
    else
        owner="root"                      # pretend it is fine in a fake test folder
    fi

    # Rule: mode at most MAX_MODE, and owner root
    if mode_is_at_most "$mode" "$max" && [ "$owner" = "root" ]; then
        record_result "$id" "OK" "$logical has safe permissions (mode $mode)" "mode=${mode} owner=${owner}"
    else
        record_result "$id" "WARN" "$logical is too open (mode $mode, owner $owner)" "mode=${mode} owner=${owner}"
    fi
}

# ---- USR-005: SUID binaries --------------------------------------------------
# Folders we search (a short list keeps the check fast).
SUID_SCOPE_DIRS="/usr/bin /usr/sbin /usr/local/bin /usr/local/sbin /usr/lib /usr/libexec /opt"

# SUID files that a normal Ubuntu installation contains. This list is only a
# fallback: any SUID file owned by an installed package is accepted too.
# Verify it on your own test machine (see the README).
STANDARD_SUID_FILES="/usr/bin/chfn /usr/bin/chsh /usr/bin/fusermount3 /usr/bin/gpasswd /usr/bin/mount /usr/bin/newgrp /usr/bin/passwd /usr/bin/su /usr/bin/sudo /usr/bin/pkexec /usr/bin/umount /usr/lib/dbus-1.0/dbus-daemon-launch-helper /usr/lib/polkit-1/polkit-agent-helper-1 /usr/lib/openssh/ssh-keysign /usr/lib/snapd/snap-confine"

# owned_by_package PATH
# Succeeds if an installed package owns the file. "dpkg -S" only reads the package
# database. It cannot be used on a fake root (tests), because the database is the real one.
owned_by_package() {
    [ "$ROOT_PREFIX" = "/" ] || return 1          # fake root: no package database, answer "no"
    command -v dpkg >/dev/null 2>&1 || return 1   # dpkg not installed: answer "no"
    local alt                                     # alternative spelling of the same path
    dpkg -S "$1" >/dev/null 2>&1 && return 0      # a package owns the file under this exact path
    # On modern Ubuntu /bin, /sbin and /lib are links to /usr/bin, /usr/sbin and /usr/lib,
    # but some packages recorded the OLD spelling (example: /bin/fusermount3).
    # dpkg compares text exactly, so we also try the old spelling.
    case "$1" in
        /usr/bin/*|/usr/sbin/*|/usr/lib/*) alt="${1#/usr}" ;;   # remove the leading "/usr"
        *) return 1 ;;                            # no alternative spelling: not owned
    esac
    dpkg -S "$alt" >/dev/null 2>&1                # success when a package owns the old spelling
}

    
check_usr_005() {
    local d dir f logical
    local unexpected="" count=0 scanned=0 pkg=0
    local incomplete=0 failed_dirs="" files
    local evidence

    for d in $SUID_SCOPE_DIRS; do
        dir=$(root_path "$d")

        # Skip directories that do not exist.
        [ -d "$dir" ] || continue

        scanned=$((scanned + 1))

        # Capture discovered files and detect scaèn errors.
        if ! files=$(find "$dir" -xdev -type f \
            -perm -4000 2>/dev/null); then

            incomplete=$((incomplete + 1))
            failed_dirs="${failed_dirs} ${d}"
        fi

        # Analyze discovered files, even if the scan
        # was only partially successful.
        while IFS= read -r f; do
            [ -n "$f" ] || continue

            count=$((count + 1))
            logical="${f#"${ROOT_PREFIX%/}"}"

            case " $STANDARD_SUID_FILES " in
                *" $logical "*)
                    ;;
                *)
                    if owned_by_package "$logical"; then
                        pkg=$((pkg + 1))
                    else
                        unexpected="${unexpected} ${logical}"
                    fi
                    ;;
            esac
        done <<< "$files"
    done

    # Build evidence for the JSON report.
    evidence="searched ${scanned} folder(s), "
    evidence+="${count} SUID file(s), "
    evidence+="${pkg} extra package-owned file(s), "
    evidence+="${incomplete} incomplete folder scan(s)"

    if [ "$incomplete" -gt 0 ]; then
        evidence+="; affected folders:${failed_dirs}"
    fi

    # Determine the final security status.
    if [ "$scanned" -eq 0 ]; then
        record_result "USR-005" "UNVERIFIABLE" \
            "none of the system folders could be searched" \
            "$evidence"

    elif [ -n "$unexpected" ]; then
        record_result "USR-005" "WARN" \
            "SUID file(s) owned by no package:${unexpected}" \
            "$evidence"

    elif [ "$incomplete" -gt 0 ]; then
        record_result "USR-005" "UNVERIFIABLE" \
            "SUID scan incomplete; run with root privileges to verify" \
            "$evidence"

    else
        record_result "USR-005" "OK" \
            "only standard or package-owned SUID files (${count} found)" \
            "$evidence"
    fi
}



# ---- run_users_module --------------------------------------------------------
# The main script calls this one function to run every control of this module.
run_users_module() {
    check_usr_001                                              # only root has UID 0
    check_file_permissions "USR-002" "/etc/shadow"  640        # shadow: 640 or stricter
    check_file_permissions "USR-003" "/etc/passwd"  644        # passwd: 644 or stricter
    check_file_permissions "USR-004" "/etc/sudoers" 440        # sudoers: 440 or stricter
    check_usr_005                                              # unexpected SUID files
}