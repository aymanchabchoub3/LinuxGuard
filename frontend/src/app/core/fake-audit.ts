import { ControlResult, ControlStatus } from './machine.model';

type Base = Pick<ControlResult, 'id' | 'module' | 'title' | 'risk' | 'recommendation'>;
type Outcome = [ControlStatus, string, string]; // status, finding, evidence

const CATALOG: Base[] = [
  { id: 'USR-001', module: 'users', title: 'Only root has UID 0', risk: 'HIGH',
    recommendation: 'Investigate every extra UID 0 account, then remove it or give it a normal UID.' },
  { id: 'USR-002', module: 'users', title: '/etc/shadow permissions', risk: 'HIGH',
    recommendation: 'Restrict the file to 640 root:shadow so users cannot read password hashes.' },
  { id: 'USR-003', module: 'users', title: '/etc/passwd permissions', risk: 'MEDIUM',
    recommendation: 'The file should be 644 and owned by root.' },
  { id: 'USR-004', module: 'users', title: '/etc/sudoers permissions', risk: 'HIGH',
    recommendation: 'The file should be 440 and owned by root.' },
  { id: 'USR-005', module: 'users', title: 'SUID binaries', risk: 'MEDIUM',
    recommendation: 'Review any SUID file that is not part of a standard package.' },
  { id: 'NET-001', module: 'network', title: 'Ports exposed on all interfaces', risk: 'MEDIUM',
    recommendation: 'Bind services to 127.0.0.1 when remote access is not needed, or block them with the firewall.' },
  { id: 'NET-002', module: 'network', title: 'Listening services review', risk: 'INFO',
    recommendation: 'Run the audit as root to see which process owns each port.' },
  { id: 'SSH-001', module: 'ssh', title: 'Root login over SSH', risk: 'HIGH',
    recommendation: 'Set "PermitRootLogin no", check that a normal admin account can log in, then reload SSH.' },
  { id: 'SSH-002', module: 'ssh', title: 'Password authentication', risk: 'MEDIUM',
    recommendation: 'Set up SSH keys first, then set "PasswordAuthentication no".' },
  { id: 'SSH-003', module: 'ssh', title: 'Empty passwords', risk: 'HIGH',
    recommendation: 'Set "PermitEmptyPasswords no".' },
  { id: 'SSH-004', module: 'ssh', title: 'X11 forwarding', risk: 'LOW',
    recommendation: 'Set "X11Forwarding no" unless graphical forwarding is needed.' },
  { id: 'FW-001', module: 'firewall', title: 'Firewall active', risk: 'HIGH',
    recommendation: 'Allow SSH first, then enable the firewall (for example with UFW).' },
];

const HARDENED: Record<string, Outcome> = {
  'USR-001': ['OK', 'Only root has UID 0.', 'awk on /etc/passwd: root'],
  'USR-002': ['OK', '/etc/shadow is 640 root:shadow.', 'stat: 640 root shadow'],
  'USR-003': ['OK', '/etc/passwd is 644 root:root.', 'stat: 644 root root'],
  'USR-004': ['OK', '/etc/sudoers is 440 root:root.', 'stat: 440 root root'],
  'USR-005': ['OK', 'Only standard SUID binaries found.', 'find -perm -4000 on system folders'],
  'NET-001': ['OK', 'Only SSH (22) listens on all interfaces.', 'ss -tuln: 0.0.0.0:22'],
  'NET-002': ['OK', 'sshd and systemd-resolved (local only).', 'ss -tulnp (root)'],
  'SSH-001': ['OK', 'PermitRootLogin is "no".', 'sshd -T: permitrootlogin no'],
  'SSH-002': ['WARN', 'Password authentication is enabled.', 'sshd -T: passwordauthentication yes'],
  'SSH-003': ['OK', 'Empty passwords are refused.', 'sshd -T: permitemptypasswords no'],
  'SSH-004': ['OK', 'X11 forwarding is disabled.', 'sshd -T: x11forwarding no'],
  'FW-001': ['OK', 'UFW is active, incoming traffic is denied by default.', 'ufw status verbose: active'],
};

const RISKY: Record<string, Outcome> = {
  'USR-001': ['WARN', 'Two accounts have UID 0: root and backdoor.', 'awk on /etc/passwd: root, backdoor'],
  'USR-002': ['WARN', '/etc/shadow is readable by every user (644).', 'stat: 644 root shadow'],
  'USR-003': ['OK', '/etc/passwd is 644 root:root.', 'stat: 644 root root'],
  'USR-004': ['OK', '/etc/sudoers is 440 root:root.', 'stat: 440 root root'],
  'USR-005': ['OK', 'Only standard SUID binaries found.', 'find -perm -4000 on system folders'],
  'NET-001': ['WARN', 'Port 8080 listens on all interfaces, besides SSH.', 'ss -tuln: 0.0.0.0:22, 0.0.0.0:8080'],
  'NET-002': ['UNVERIFIABLE', 'Process names cannot be read without root.', 'ss -p needs root; the audit ran as a normal user'],
  'SSH-001': ['WARN', 'Root can log in over SSH.', 'sshd -T: permitrootlogin yes'],
  'SSH-002': ['WARN', 'Password authentication is enabled.', 'sshd -T: passwordauthentication yes'],
  'SSH-003': ['OK', 'Empty passwords are refused.', 'sshd -T: permitemptypasswords no'],
  'SSH-004': ['WARN', 'X11 forwarding is enabled.', 'sshd -T: x11forwarding yes'],
  'FW-001': ['WARN', 'UFW is inactive: nothing filters incoming traffic.', 'ufw status: inactive'],
};

/** Simulated audit results. Replaced by real results once the backend exists. */
export function fakeControls(risky: boolean): ControlResult[] {
  const outcomes = risky ? RISKY : HARDENED;
  return CATALOG.map(c => {
    const [status, finding, evidence] = outcomes[c.id];
    return { ...c, status, finding, evidence };
  });
}
