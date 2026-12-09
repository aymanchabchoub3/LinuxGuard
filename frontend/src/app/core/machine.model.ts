export type SshStatus = 'unknown' | 'testing' | 'online' | 'offline';

export type ControlStatus = 'OK' | 'WARN' | 'UNVERIFIABLE';
export type Risk = 'HIGH' | 'MEDIUM' | 'LOW' | 'INFO';
export type ControlModule = 'users' | 'network' | 'ssh' | 'firewall';

export interface ControlResult {
  id: string;
  module: ControlModule;
  title: string;
  status: ControlStatus;
  risk: Risk;
  finding: string;
  recommendation: string;
  evidence: string;
}

export interface AuditSummary {
  date: string;
  ok: number;
  warn: number;
  unverifiable: number;
}

export interface Machine {
  id: string;
  name: string;
  host: string;
  port: number;
  username: string;
  keyPath: string;
  sshStatus: SshStatus;
  auditing: boolean;
  lastAudit?: AuditSummary;
}

export interface AuditRecord {
  id: string;
  machineId: string;
  machineName: string;
  date: string;
  ok: number;
  warn: number;
  unverifiable: number;
  controls: ControlResult[];
}
