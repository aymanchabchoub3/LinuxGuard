# Test environments

Both VMs: Ubuntu 26.04.1 LTS Server, user `vboxuser`, VirtualBox, NAT network.
A snapshot exists for each VM and is restored before each test.

## VM-A: hardened
- Hostname: VM-A-Hardened. SSH port forward: host 2222 to guest 22.
- SSH: `PermitRootLogin no`, `X11Forwarding no` (file `/etc/ssh/sshd_config.d/99-hardening.conf`).
  `PasswordAuthentication` is left on purpose, so SSH-002 is the only expected WARN.
- Firewall: UFW active, default deny incoming, OpenSSH allowed.
- Snapshot: "VM-A baseline (hardened)".

## VM-B: risky (full clone of VM-A)
- Hostname: VM-B-Risky. SSH port forward: host 2223 to guest 22.
- Deliberate weaknesses:
  1. `PermitRootLogin yes` and `X11Forwarding yes` (same override file)
  2. UFW disabled
  3. Port 8080 listening on all interfaces (systemd service `risky-listener`)
  4. Extra account `backdoor` with UID 0
  5. `/etc/shadow` mode 644
- Snapshot: "VM-B baseline (risky)".

## Expected audit results

| Control | VM-A | VM-B |
|---|---|---|
| USR-001 | OK | WARN |
| USR-002 | OK | WARN |
| NET-001 | OK | WARN |
| SSH-001 | OK | WARN |
| SSH-002 | WARN | WARN |
| SSH-004 | OK | WARN |
| FW-001 | OK | WARN |
| NET-002 | OK (root) | UNVERIFIABLE (no root) |

## Useful commands
```bash
ssh -p 2222 vboxuser@localhost     # VM-A
ssh -p 2223 vboxuser@localhost     # VM-B
sudo sshd -T | grep -Ei "permitrootlogin|passwordauthentication|permitemptypasswords|x11forwarding"
```
