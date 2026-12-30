#!/bin/bash -p
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077

fail() { printf 'Installation stopped: %s\n' "$*" >&2; exit 1; }
(( EUID == 0 && $# == 1 )) || fail "run sudo ./scripts/install-privileged.sh USER"
user=$1
[[ $user =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]] || fail "invalid username"
uid=$(id -u -- "$user") || fail "unknown account"
(( uid > 0 )) || fail "choose an ordinary audit account, not root"
[[ -x /usr/sbin/visudo ]] || fail "install sudo first"

src=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
dest=/opt/linuxguard-privileged-v040
rule=/etc/sudoers.d/linuxguard-audit-v040

protected_dir() {
    local d=$1 mode
    [[ -d $d && ! -L $d && $(stat -c %u -- "$d") == 0 ]] || return 1
    mode=$(stat -c %a -- "$d")
    (( (8#$mode & 022) == 0 ))
}
for d in / /opt /etc /etc/sudoers.d; do
    protected_dir "$d" || fail "$d must be a protected root-owned directory"
done
[[ ! -e $dest && ! -L $dest && ! -e $rule && ! -L $rule ]] ||
    fail "existing installation; use the uninstall script first"
# Check existing policy before changing it.
/usr/sbin/visudo -c >/dev/null || fail "existing sudoers configuration is invalid"

stage=$(mktemp -d /opt/.linuxguard-v040.XXXXXXXX)
rule_tmp=""
published=0
rule_published=0
success=0
cleanup() {
    [[ -z $rule_tmp ]] || rm -f -- "$rule_tmp"
    [[ ! -d $stage ]] || rm -rf -- "$stage"
    if (( ! success )); then
        if (( rule_published )); then rm -f -- "$rule"; fi
        if (( published )); then rm -rf -- "$dest"; fi
    fi
}
trap cleanup EXIT

install -d -o root -g root -m 755 "$stage/lib"
install -o root -g root -m 755 "$src/auditor/linuxguard.sh" "$stage/linuxguard.sh"
for lib in common users ssh network firewall; do
    install -o root -g root -m 644 "$src/auditor/lib/$lib.sh" "$stage/lib/$lib.sh"
done
install -o root -g root -m 755 "$src/scripts/privileged-audit.sh" "$stage/run-audit"
for f in "$stage/linuxguard.sh" "$stage/run-audit" "$stage/lib/"*.sh; do
    /bin/bash -n "$f"
done

rule_tmp=$(mktemp /etc/sudoers.d/.linuxguard-v040.XXXXXXXX)
printf '%s ALL=(root) NOPASSWD: NOSETENV: %s/run-audit ""\n' "$user" "$dest" > "$rule_tmp"
chown root:root "$rule_tmp"
chmod 0440 "$rule_tmp"
/usr/sbin/visudo -cf "$rule_tmp" >/dev/null

# Keep the whole executable tree root-owned and non-writable to the account.
chmod 0755 "$stage"
mv -T -- "$stage" "$dest"
published=1
mv -T -- "$rule_tmp" "$rule"
rule_published=1
/usr/sbin/visudo -c >/dev/null
success=1
printf 'Installed for %s. Test as that account: sudo -n -- %s/run-audit\n' "$user" "$dest"
