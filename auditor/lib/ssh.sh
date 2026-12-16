
#!/usr/bin/env bash

# =============================================================================
# LinuxGuard - SSH Security Audit Module
# =============================================================================
#
# PURPOSE:
#   Audit the security configuration of the OpenSSH server.
#
# PROJECT FEATURE:
#   F3 - SSH configuration auditing.
#
# SECURITY CONTROLS:
#   SSH-001 : Root login over SSH       (HIGH risk)
#   SSH-002 : Password authentication   (MEDIUM risk)
#   SSH-003 : Empty passwords           (HIGH risk)
#   SSH-004 : X11 forwarding            (LOW risk)
#
# POSSIBLE RESULTS:
#   OK           : The setting satisfies our security policy.
#   WARN         : A potentially insecure setting was detected.
#   UNVERIFIABLE : The setting could not be evaluated reliably.
#
# IMPORTANT:
#   This module is read-only.
#   It never modifies SSH files, starts SSH, or restarts services.
#
#   This file is loaded by linuxguard.sh.
#   The record_result function is provided by common.sh.
# =============================================================================


# =============================================================================
# SECTION 1 - SHARED VARIABLES
# =============================================================================

# Stores the complete output of the "sshd -T" command.
#
# Instead of executing sshd -T four times (once for each control),
# we execute it once and store its output in this variable.
#
# This technique is called caching.

SSH_EFFECTIVE_CONFIG=""


# Indicates where the SSH configuration comes from.
#
# Possible values:
#
#   "sshd -T"     : Configuration obtained from OpenSSH itself.
#   "fixture"     : Configuration obtained from simulated test files.
#   "unavailable" : Configuration could not be evaluated.
#
# This information is also included in the JSON report.

SSH_CONFIG_SOURCE=""


# =============================================================================
# SECTION 2 - LOAD THE SSH CONFIGURATION
# =============================================================================
#
# Function: load_ssh_config
#
# Purpose:
#   Determine how the SSH configuration should be obtained.
#
# Returns:
#   0 = Success
#   1 = Failure
#
# In Bash, an exit status of 0 means success.
# A nonzero exit status indicates failure.
# =============================================================================

load_ssh_config() {

    # Reset the variables before starting a new SSH audit.
    # This prevents old configuration data from being reused.

    SSH_EFFECTIVE_CONFIG=""
    SSH_CONFIG_SOURCE=""


    # -------------------------------------------------------------------------
    # STEP 1: Determine whether we are auditing a test fixture.
    # -------------------------------------------------------------------------

    # ROOT_PREFIX is defined by the main LinuxGuard script.
    #
    # Real system:
    #   ROOT_PREFIX="" or "/"
    #
    # Test fixture:
    #   ROOT_PREFIX="/tmp/test-system"
    #
    # ${ROOT_PREFIX%/} removes one trailing slash, if present.
    #
    # The -n operator checks whether a string is NOT empty.
    #
    # If ROOT_PREFIX is not empty after removing the trailing slash,
    # we are auditing an alternative filesystem.

    if [ -n "${ROOT_PREFIX%/}" ]; then

        # Do not execute the real system's sshd command.
        # Otherwise, the tests would accidentally audit the host.

        SSH_CONFIG_SOURCE="fixture"

        # Return success and exit this function.
        return 0
    fi


    # -------------------------------------------------------------------------
    # STEP 2: Check whether the OpenSSH executable is available.
    # -------------------------------------------------------------------------

    # /usr/sbin/sshd is the OpenSSH server executable.
    #
    # -x checks whether a file exists and is executable.
    # ! reverses the result of the condition.
    #
    # Therefore, this condition means:
    # "If sshd is not executable..."

    if [ ! -x /usr/sbin/sshd ]; then

        SSH_CONFIG_SOURCE="unavailable"

        # Return failure because native evaluation is unavailable.
        return 1
    fi


    # -------------------------------------------------------------------------
    # STEP 3: Obtain the effective SSH configuration.
    # -------------------------------------------------------------------------

    # sshd -T evaluates and prints the effective global configuration.
    #
    # It handles OpenSSH defaults and included configuration files.
    # It does not start the SSH server.
    #
    # $(command) executes a command and captures its output.
    #
    # 2>/dev/null redirects error messages to /dev/null,
    # preventing them from cluttering the audit terminal.
    #
    # && means AND:
    # Both conditions must succeed:
    #
    #   1. sshd -T must execute successfully.
    #   2. Its captured output must not be empty.

    if SSH_EFFECTIVE_CONFIG=$(/usr/sbin/sshd -T 2>/dev/null) &&
       [ -n "$SSH_EFFECTIVE_CONFIG" ]; then

        # Remember that the configuration comes from OpenSSH.
        SSH_CONFIG_SOURCE="sshd -T"

        return 0
    fi


    # -------------------------------------------------------------------------
    # STEP 4: Handle evaluation failure.
    # -------------------------------------------------------------------------

    # If we reach this point, sshd -T failed or returned no output.
    #
    # Possible reasons:
    #   - Insufficient permissions.
    #   - Invalid SSH configuration.
    #   - Missing SSH host keys or required resources.
    #
    # We must not assume that the system is secure.

    SSH_CONFIG_SOURCE="unavailable"

    return 1
}


# =============================================================================
# SECTION 3 - EXTRACT ONE SSH CONFIGURATION VALUE
# =============================================================================
#
# Function: get_ssh_value
#
# Purpose:
#   Find the value of one SSH configuration directive.
#
# Arguments:
#   $1 = Directive name
#   $2 = Default value used by the fixture parser
#
# Example:
#   get_ssh_value "PasswordAuthentication" "yes"
#
# Possible output:
#   yes
#
# Returns:
#   0 = Value obtained successfully
#   1 = Value could not be obtained
# =============================================================================

get_ssh_value() {

    # "local" creates variables that belong only to this function.
    #
    # $1 is the first argument passed to the function.
    # $2 is the second argument.

    local directive="$1"
    local default="$2"

    # Variables used when reading fixture files.
    #
    # main  : Path to the main SSH configuration file.
    # dir   : Path to the additional configuration directory.
    # f     : Current file being examined.
    # value : Value extracted from the configuration.
    # found : Indicates whether at least one file was readable.

    local main dir f value found=0


    # -------------------------------------------------------------------------
    # STEP 1: Read the cached configuration on a real system.
    # -------------------------------------------------------------------------

    # The = operator compares two strings.
    #
    # If the configuration source is "sshd -T", we already have
    # the effective configuration stored in SSH_EFFECTIVE_CONFIG.

    if [ "$SSH_CONFIG_SOURCE" = "sshd -T" ]; then

        # printf prints the cached configuration.
        #
        # %s represents a string.
        # \n adds a newline.
        #
        # The pipe operator | sends the output of printf
        # to the awk command.
        #
        # awk is a text-processing tool.
        #
        # -v key="$directive" passes a Bash variable to awk.
        #
        # Example input:
        #   PermitRootLogin prohibit-password
        #   PasswordAuthentication yes
        #   PermitEmptyPasswords no
        #
        # If directive="PasswordAuthentication",
        # awk searches for that directive and extracts "yes".

        value=$(printf '%s\n' "$SSH_EFFECTIVE_CONFIG" |
            awk -v key="$directive" '

                # BEGIN runs once before processing any lines.
                # Convert the requested directive to lowercase.

                BEGIN { key = tolower(key) }

                # In awk:
                #   $1 = First field (directive name)
                #   $2 = Second field (directive value)
                #
                # Compare the directive names in lowercase
                # to make the search case-insensitive.

                tolower($1) == key {

                    # Print the value in lowercase.
                    print tolower($2)

                    # Stop searching after finding the first match.
                    exit
                }
            ')


        # Check whether a value was found.
        #
        # || means OR.
        #
        # If the string is empty, return failure.

        [ -n "$value" ] || return 1


        # Print the extracted value.
        # The calling function can capture this output using $(...).

        printf '%s\n' "$value"

        return 0
    fi


    # -------------------------------------------------------------------------
    # STEP 2: Handle an unavailable configuration source.
    # -------------------------------------------------------------------------

    # != means "not equal".
    #
    # If the source is neither "sshd -T" nor "fixture",
    # configuration evaluation is unavailable.
    #
    # Return failure rather than guessing a value.

    if [ "$SSH_CONFIG_SOURCE" != "fixture" ]; then

        return 1
    fi


    # -------------------------------------------------------------------------
    # STEP 3: Construct paths for the fixture environment.
    # -------------------------------------------------------------------------

    # Example:
    #
    # ROOT_PREFIX="/tmp/test-system"
    #
    # main becomes:
    # /tmp/test-system/etc/ssh/sshd_config
    #
    # dir becomes:
    # /tmp/test-system/etc/ssh/sshd_config.d
    #
    # This ensures that the tests read simulated files
    # instead of the actual host configuration.

    main="${ROOT_PREFIX%/}/etc/ssh/sshd_config"

    dir="${ROOT_PREFIX%/}/etc/ssh/sshd_config.d"


    # -------------------------------------------------------------------------
    # STEP 4: Search the fixture configuration files.
    # -------------------------------------------------------------------------

    # A for loop repeats commands for each item in a list.
    #
    # *.conf matches files ending with .conf.
    #
    # The simplified fixture parser reads:
    #   1. Additional .conf files in shell glob order.
    #   2. The main sshd_config file.
    #
    # The first matching value is returned.
    #
    # NOTE:
    # This is the project's fixture convention.
    # It is not a complete implementation of OpenSSH's
    # Include and Match configuration rules.

    for f in "$dir"/*.conf "$main"; do

        # -r checks whether a file is readable.
        #
        # If the file is not readable, "continue" skips
        # the current iteration and moves to the next file.

        [ -r "$f" ] || continue


        # Remember that at least one file was readable.

        found=1


        # Use awk to search for the requested directive
        # inside the current configuration file.

        value=$(awk -v key="$directive" '

            # Convert the requested directive to lowercase.

            BEGIN { key = tolower(key) }

            # Ignore commented lines.
            #
            # ^           = Beginning of the line
            # [[:space:]] = Whitespace character
            # *           = Zero or more occurrences
            # #           = Comment character
            #
            # "next" skips the current line.

            /^[[:space:]]*#/ { next }

            # Compare the first field with the requested directive.
            # Print the second field and stop when a match is found.

            tolower($1) == key {
                print tolower($2)
                exit
            }

        ' "$f")


        # If a nonempty value was found, return it immediately.
        #
        # This implements the fixture parser's first-value-wins rule.

        if [ -n "$value" ]; then

            echo "$value"

            return 0
        fi

    done


    # -------------------------------------------------------------------------
    # STEP 5: Check whether any configuration file was readable.
    # -------------------------------------------------------------------------

    # -eq compares integer values.
    #
    # If found is still 0, no configuration file could be read.
    # We cannot determine the requested setting.

    if [ "$found" -eq 0 ]; then

        return 1
    fi


    # -------------------------------------------------------------------------
    # STEP 6: Return the fixture's default value.
    # -------------------------------------------------------------------------

    # If at least one file was readable but the directive was
    # not found, use the default supplied by run_ssh_module.
    #
    # These are project-defined fixture defaults.
    # Real system defaults come from sshd -T instead.

    echo "$default"
}


# =============================================================================
# SECTION 4 - EVALUATE ONE SSH SECURITY CONTROL
# =============================================================================
#
# Function: check_ssh
#
# Purpose:
#   Obtain a directive's value, validate it, determine its
#   security status, and record the result.
#
# Arguments:
#   $1 = Control ID
#   $2 = SSH directive
#   $3 = Default value for fixtures
#   $4 = Value considered risky by the project
#
# Example:
#
# check_ssh "SSH-002" "PasswordAuthentication" "yes" "yes"
#
# This means:
#   Control ID    = SSH-002
#   Directive     = PasswordAuthentication
#   Default value = yes
#   Risky value   = yes
# =============================================================================

check_ssh() {

    # Store the four function arguments in named local variables.

    local id="$1"
    local directive="$2"
    local default="$3"
    local bad="$4"

    # value    : Actual value obtained from the configuration.
    # evidence : Supporting information included in the report.

    local value evidence


    # -------------------------------------------------------------------------
    # STEP 1: Obtain the configuration value.
    # -------------------------------------------------------------------------

    # Call get_ssh_value and capture its printed output.
    #
    # If the function returns failure, the ! operator makes
    # the condition true and we enter the if block.

    if ! value=$(get_ssh_value "$directive" "$default"); then

        # record_result is defined in common.sh.
        #
        # Arguments:
        #   1. Control ID
        #   2. Status
        #   3. Finding
        #   4. Evidence
        #
        # The title, risk level and recommendation are
        # obtained from the project's control catalog.

        record_result "$id" "UNVERIFIABLE" \
            "cannot evaluate the effective SSH configuration" \
            "source=${SSH_CONFIG_SOURCE}; check permissions and SSH configuration"

        # Stop evaluating this control.
        return
    fi


    # -------------------------------------------------------------------------
    # STEP 2: Build the evidence.
    # -------------------------------------------------------------------------

    # Example:
    #
    # PasswordAuthentication=yes; source=sshd -T
    #
    # Evidence explains where the value came from.

    evidence="$directive=$value; source=${SSH_CONFIG_SOURCE}"


    # If native evaluation was used, specify its scope.

    if [ "$SSH_CONFIG_SOURCE" = "sshd -T" ]; then

        # += appends text to an existing Bash string.

        evidence+="; scope=global configuration"
    fi


    # -------------------------------------------------------------------------
    # STEP 3: Validate the configuration value.
    # -------------------------------------------------------------------------

    # A case statement compares a value against several patterns.
    #
    # We combine the directive and its value using a colon.
    #
    # Example:
    #   PasswordAuthentication:yes
    #
    # This allows us to check whether the value is valid
    # for that particular directive.
    #
    # The | symbol separates alternative case patterns.
    # The \ symbol continues the statement on the next line.
    # The ;; symbol ends a case branch.

    case "$directive:$value" in

        # List of accepted directive/value combinations.
        #
        # Accepted means syntactically recognized,
        # not necessarily secure.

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

            # The value is recognized.
            # Continue to the security evaluation below.
            ;;


        # * matches anything not listed above.
        #
        # An unknown or invalid value must not be marked OK.

        *)

            record_result "$id" "UNVERIFIABLE" \
                "$directive has an unexpected value '$value'" \
                "$evidence"

            return
            ;;

    esac


    # -------------------------------------------------------------------------
    # STEP 4: Determine the security status.
    # -------------------------------------------------------------------------

    # Compare the actual configuration value with the risky value.
    #
    # Example:
    #
    # value="yes"
    # bad="yes"
    #
    # The values are equal, so the result is WARN.

    if [ "$value" = "$bad" ]; then

        record_result "$id" "WARN" \
            "$directive is '$value'" \
            "$evidence"

    else

        # The value is recognized and does not match
        # the risky value defined by the project's policy.
        #
        # Record an OK result for this control.

        record_result "$id" "OK" \
            "$directive is '$value'" \
            "$evidence"

    fi
}


# =============================================================================
# SECTION 5 - RUN ALL SSH SECURITY CONTROLS
# =============================================================================
#
# Function: run_ssh_module
#
# Purpose:
#   Entry point of the SSH module.
#
# This function is called by the main linuxguard.sh script.
# =============================================================================

run_ssh_module() {

    # Load the SSH configuration once.
    #
    # || true prevents a configuration loading failure
    # from stopping the entire audit at this point.
    #
    # If loading fails, each SSH control will independently
    # record an UNVERIFIABLE result.

    load_ssh_config || true


    # Each check_ssh call receives four arguments:
    #
    # 1. Control ID
    # 2. SSH directive name
    # 3. Default value for test fixtures
    # 4. Value considered risky


    # SSH-001: Check direct root login.
    # WARN if PermitRootLogin is "yes".

    check_ssh "SSH-001" "PermitRootLogin" \
        "prohibit-password" "yes"


    # SSH-002: Check password authentication.
    # WARN if PasswordAuthentication is "yes".

    check_ssh "SSH-002" "PasswordAuthentication" \
        "yes" "yes"


    # SSH-003: Check empty password authentication.
    # WARN if PermitEmptyPasswords is "yes".

    check_ssh "SSH-003" "PermitEmptyPasswords" \
        "no" "yes"


    # SSH-004: Check X11 forwarding.
    # WARN if X11Forwarding is "yes".

    check_ssh "SSH-004" "X11Forwarding" \
        "no" "yes"
}

# =============================================================================
# END OF SSH MODULE
# =============================================================================
