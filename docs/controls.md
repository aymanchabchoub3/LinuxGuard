# LinuxGuard controls catalog

Target system: Ubuntu 26.04 LTS. All controls are read-only. Nothing is ever modified.

## How to read an entry
- **Status** (what the audit found): `OK`, `WARN`, or `UNVERIFIABLE`.
- **Risk** (how serious a WARN would be): `HIGH`, `MEDIUM`, `LOW`, `INFO`.
- **Recommendation**: advice for a human. It is never applied automatically.
- `UNVERIFIABLE` is used whenever a check cannot be done, for example when a
  file or command needs root and the audit runs as a normal user.

---

## Module: Users and sensitive files (F1)

### USR-001: Only root has UID 0
- Source: `/etc/passwd` (third field). Needs root: no.
- OK: only `root` has UID 0. WARN: another account has UID 0.
- Unverifiable: file unreadable. Risk: HIGH.
- Recommendation: investigate every extra UID 0 account, then remove it or give it a normal UID.

### USR-002: /etc/shadow permissions
- Source: `stat` on `/etc/shadow`. Needs root: no for the mode, yes to read contents.
- OK: mode 640 or stricter, owner root. WARN: readable by others.
- Unverifiable: file cannot be inspected. Risk: HIGH.
- Recommendation: restrict to 640 root:shadow.

### USR-003: /etc/passwd permissions
- Source: `stat`. OK: 644 or stricter, owner root. WARN otherwise. Risk: MEDIUM.

### USR-004: /etc/sudoers permissions
- Source: `stat`. OK: 440 or stricter, owner root. WARN otherwise.
- Unverifiable: not accessible without root. Risk: HIGH.

### USR-005: SUID binaries
- Source: `find` with `-perm -4000` on system folders. OK: only standard binaries. WARN: unexpected ones.
- Scope is limited to a list of folders so the check stays fast. Risk: MEDIUM.

## Module: Network (F2)

### NET-001: Ports exposed on all interfaces
- Source: `ss -tuln` (fallback `netstat -tuln`). Needs root: no.
- OK: only expected ports (SSH). WARN: extra listeners on `0.0.0.0` or `::`. Risk: MEDIUM.
- Recommendation: bind services to 127.0.0.1 when remote access is not needed, or filter with the firewall.

### NET-002: Listening services review
- Source: `ss -tulnp`. Process names need root.
- Unverifiable without root. Risk: INFO.

## Module: SSH (F3)

Values come from `sshd -T` when running as root. Otherwise the audit reads
`/etc/ssh/sshd_config` and `/etc/ssh/sshd_config.d/*.conf` and applies the defaults below.
Files in `sshd_config.d` are read first, and the first value found wins.

### SSH-001: Root login over SSH
- Directive `PermitRootLogin`. OK: `no` or `prohibit-password`. WARN: `yes`. Risk: HIGH.
- Recommendation: set `PermitRootLogin no`, check that a normal admin can log in, reload SSH.

### SSH-002: Password authentication
- Directive `PasswordAuthentication`. OK: `no`. WARN: `yes` or unset (default `yes`). Risk: MEDIUM.
- Recommendation: set up SSH keys first, then set `PasswordAuthentication no`.

### SSH-003: Empty passwords
- Directive `PermitEmptyPasswords`. OK: `no` or unset (default `no`). WARN: `yes`. Risk: HIGH.

### SSH-004: X11 forwarding
- Directive `X11Forwarding`. OK: `no`. WARN: `yes`. Risk: LOW.

### Verified defaults (Ubuntu 26.04.1 LTS, checked with `sudo sshd -T` on VM-A)

| Directive | Effective value | Written in sshd_config? |
|---|---|---|
| PermitRootLogin | prohibit-password | no (default) |
| PasswordAuthentication | yes | no (default) |
| PermitEmptyPasswords | no | no (default) |
| X11Forwarding | yes | yes |

## Module: Firewall (F4)

### FW-001: Firewall active
- Detection order: `ufw`, `firewall-cmd`, `nft`, `iptables`.
- OK: an active firewall with a default deny for incoming traffic.
- WARN: no active firewall, or no supported tool installed.
- Unverifiable: tool present but root is needed to read its state. Risk: HIGH.
- Recommendation: allow SSH first, then enable the firewall.

---

## Security score

The dashboard summarizes an audit with a score out of 100:
`100 - (12 x HIGH warnings + 6 x MEDIUM + 2 x LOW)`, where an UNVERIFIABLE control
costs half of what its warning would. INFO controls cost nothing.

| Score | Grade |
|---|---|
| 90 to 100 | Good |
| 70 to 89 | Fair |
| 50 to 69 | Poor |
| 0 to 49 | Critical |

Expected on the test VMs: VM-A 94 (Good), VM-B 38 (Critical).
