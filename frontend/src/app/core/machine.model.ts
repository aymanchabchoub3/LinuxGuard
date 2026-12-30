export type AuditMode = 'standard' | 'privileged';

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

export interface Machine {
  mode?: "local" | "ssh";
  id: string;
  name: string;
  host: string;
  port: number;
  username: string;
  keyPath: string;
  sshStatus: SshStatus;
  auditing: boolean;
}

export interface AuditRecord {
  auditMode?: AuditMode | "imported";
  storedAt?: string;
  duplicate?: boolean;
  source?: "local" | "ssh" | "imported";
  version?: string;
  host?: string;
  system?: string;
  privileges?: string;
  id: string;
  machineId: string;
  machineName: string;
  /** ISO 8601 date */
  date: string;
  ok: number;
  warn: number;
  unverifiable: number;
  /** Security score from 0 to 100 (see scoring.ts) */
  score: number;
  controls: ControlResult[];
}
