import { AuditMode, AuditRecord, Machine } from './machine.model';

export type MachineInput = Pick<Machine, 'name' | 'host' | 'port' | 'username' | 'keyPath' | 'mode'>;
export interface State { machines: Machine[]; history: AuditRecord[]; }

async function request<T>(path: string, method = 'GET', body?: unknown): Promise<T> {
  const response = await fetch('/api' + path, {
    method,
    headers: { 'X-LinuxGuard': '1', ...(body === undefined ? {} : { 'Content-Type': 'application/json' }) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let result: any;
  try { result = await response.json(); }
  catch { throw new Error('Backend unavailable or returned an invalid response.'); }
  if (!response.ok) throw new Error(result.error || `Request failed (${response.status})`);
  return result as T;
}

export const api = {
  state: () => request<State>('/state'),
  add: (input: MachineInput) => request<Machine>('/machines', 'POST', input),
  remove: (id: string) => request('/machines/' + id, 'DELETE'),
  clear: () => request('/history', 'DELETE'),
  test: (id: string) => request<{status: string}>('/machines/' + id + '/test', 'POST'),
  audit: (id: string, mode: AuditMode = 'standard') => request<AuditRecord>('/machines/' + id + '/audit', 'POST', {mode}),
  importReport: (id: string, report: unknown) => request<AuditRecord>('/machines/' + id + '/import', 'POST', report),
};
