# LinuxGuard recommendations

This list explains, for each implemented control, **why** it matters and **what to do**.
LinuxGuard only gives advice. It never applies any change itself.

Target system: Ubuntu 26.04 LTS. Every command below needs `sudo`.

## How to apply them

1. **Work in risk order.** Fix `HIGH` first, then `MEDIUM`, then `LOW`. The dashboard score
   follows the same order: a HIGH warning costs 12 points, MEDIUM 6, LOW 2.
2. **Never lock yourself out.** For SSH and firewall changes, keep one working session open
   while you test a second one.
3. **Run the audit again after every change** and compare the two reports (Compare page).
4. **Treat UNVERIFIABLE as "not checked yet".** Run the audit again with `sudo` to get a real answer.

---

## HIGH risk

### USR-001: Only root has UID 0
- **Why:** UID 0 means full control of the machine. An extra account with UID 0 is a classic
  way for an attacker to keep hidden administrator access.
- **Do:** list the extra account(s) from the evidence, check if you recognise them (`last`,
  their home folder, when they were created), then remove them (`userdel`) or give them a
  normal UID (`usermod -u`).
- **Careful:** never remove `root`. Check that no service uses the account before deleting it.

### USR-002: /etc/shadow permissions
- **Why:** this file stores the password hashes. If ordinary users can read it, they can copy
  the hashes and try to crack them offline, without limits on the number of attempts.
- **Do:** `chown root:shadow /etc/shadow && chmod 640 /etc/shadow`
- **Careful:** a wrong owner or mode can break logins and password changes. Use exactly these values.

### USR-004: /etc/sudoers permissions
- **Why:** this file decides who can become administrator. If ordinary users can modify it, any
  of them can give themselves full control of the machine.
- **Do:** `chown root:root /etc/sudoers && chmod 440 /etc/sudoers`. To edit the rules, always use
  `sudo visudo`, which checks the syntax before saving.
- **Careful:** a broken sudoers file can lock every administrator out. Never edit it with a normal editor.

### SSH-001: Root login over SSH
- **Why:** `root` exists on every machine, so attackers only need to guess one password.
  The Ubuntu default (`prohibit-password`) already blocks password logins for root; `yes` allows them.
- **Do:** make sure a normal admin account with `sudo` can log in, then set
  `PermitRootLogin no`, check the file with `sudo sshd -t`, and reload with
  `sudo systemctl reload ssh`.
- **Careful:** test the admin login in a second session before closing the first one.

### SSH-003: Empty passwords
- **Why:** if empty passwords are accepted, any account without a password can be entered
  by anyone who knows its name.
- **Do:** set `PermitEmptyPasswords no` (this is already the default), check with `sudo sshd -t`,
  and reload SSH. Also look for accounts without a password.
- **Careful:** none beyond the usual SSH test in a second session.

### FW-001: Firewall active
- **Why:** a firewall that blocks incoming connections by default reduces what an attacker
  can reach, even if a service is started by mistake.
- **Do:** allow SSH first, then enable the firewall:
  `sudo ufw allow OpenSSH && sudo ufw enable`. By default `ufw` denies incoming traffic.
- **Careful:** if you enable the firewall before allowing SSH on a remote machine, you lose access.

---

## MEDIUM risk

### SSH-002: Password authentication
- **Why:** passwords can be guessed by automated attacks. SSH keys are far harder to attack.
  On Ubuntu password login is enabled by default (verified on VM-A).
- **Do:** create a key pair, copy the public key to the server (`ssh-copy-id`), check that key login
  works, then set `PasswordAuthentication no`, run `sudo sshd -t` and reload SSH.
- **Careful:** disabling passwords before keys work locks everyone out.

### USR-003: /etc/passwd permissions
- **Why:** this file lists every account (name, UID, shell). Everybody must be able to read it, but
  if ordinary users can modify it, they can create accounts or change a UID to 0.
- **Do:** `chown root:root /etc/passwd && chmod 644 /etc/passwd`
- **Careful:** do not make it stricter than 644: many programs read it as a normal user.

### USR-005: SUID binaries
- **Why:** a SUID file runs with the rights of its owner, often root, whoever starts it. A SUID
  file that is not part of the system is a classic way for an attacker to come back as root.
- **Do:** for each file reported, find the package that owns it (`dpkg -S /path/to/file`). If no
  package owns it, investigate it, keep a copy as evidence if needed, then remove the SUID bit
  (`chmod u-s FILE`) or delete the file.
- **Careful:** some SUID files are legitimate but missing from LinuxGuard's list
  (`STANDARD_SUID_FILES`). Check before removing, and add them to the list if they are normal.

### NET-001: Ports exposed on all interfaces
- **Why:** each service listening on `0.0.0.0` or `[::]` can be reached from other machines,
  so each one adds attack surface. Only services you meant to publish should be there.
- **Do:** find the owner with `sudo ss -tulnp`. If the service is not needed, stop and disable it.
  If it is only used locally, configure it to listen on `127.0.0.1`. Otherwise block it with the firewall.
- **Careful:** do not disable a service before knowing what depends on it. If a port is really
  expected, add it to `EXPECTED_PORTS` in `auditor/lib/network.sh`.

---

## LOW risk

### SSH-004: X11 forwarding
- **Why:** X11 forwarding lets graphical programs run over SSH. It exposes the user's graphical
  session to the remote machine, and most servers never use it.
- **Do:** set `X11Forwarding no`, run `sudo sshd -t` and reload SSH.
- **Careful:** only keep it enabled if someone really needs graphical programs over SSH.

---

---

## INFO

### NET-002: Listening services review
- **Why:** to secure a port you need to know which program owns it. This control never raises a
  warning, it only lists the services (for example `sshd tcp/22 (all interfaces)`).
- **Do:** run the audit with `sudo` so program names are visible. Compare the list with what the
  machine is supposed to run, and follow NET-001 for anything unexpected.
- **Careful:** a normal user gets `UNVERIFIABLE`, because process names are hidden from them.