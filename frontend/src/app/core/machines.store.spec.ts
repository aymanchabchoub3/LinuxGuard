import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';
import { AuditRecord, Machine } from './machine.model';
import { MachinesStore } from './machines.store';
import { api } from './api';

const machine: Machine = {
  id: 'vm-a', name: 'VM-A', host: 'localhost', port: 22, username: 'kali',
  keyPath: '', mode: 'local', auditing: false, sshStatus: 'unknown',
};
const record: AuditRecord = {
  id: 'r1', machineId: machine.id, machineName: machine.name,
  date: '2026-12-30T10:00:00Z', ok: 12, warn: 0, unverifiable: 0, score: 100, controls: [],
};

describe('MachinesStore', () => {
  beforeEach(() => {
    vi.spyOn(api, 'state').mockResolvedValue({ machines: [machine], history: [] });
  });
  afterEach(() => vi.restoreAllMocks());

  it('adds and removes a machine through the API', async () => {
    const store = TestBed.inject(MachinesStore);
    await store.load();
    vi.spyOn(api, 'add').mockResolvedValue({...machine, id: 'second'});
    vi.spyOn(api, 'remove').mockResolvedValue({ok: true});
    expect(await store.add(machine)).toBe(true);
    expect(store.machines().length).toBe(2);
    await store.remove('second');
    expect(store.machines().length).toBe(1);
  });

  it('keeps the newest real audit returned by the API', async () => {
    const store = TestBed.inject(MachinesStore);
    await store.load();
    vi.spyOn(api, 'audit').mockResolvedValue(record);
    await store.audit(machine.id);
    expect(store.latestByMachine().get(machine.id)?.id).toBe('r1');
    expect(store.latest().length).toBe(1);
    expect(store.machines()[0].auditing).toBe(false);
  });

  it('separates the latest report from the last fully verified report', async () => {
    const full = {...record, privileges: 'root'};
    const partial = {...record, id: 'r2', date: '2026-12-30T11:00:00Z', score: 75,
      ok: 5, unverifiable: 7, privileges: 'normal user'};
    vi.mocked(api.state).mockResolvedValue({machines: [machine], history: [partial, full]});
    const store = TestBed.inject(MachinesStore);
    await store.load();
    expect(store.latestByMachine().get(machine.id)?.score).toBe(75);
    expect(store.latestCompleteByMachine().get(machine.id)?.score).toBe(100);
  });

  it('sends explicit privileged mode and preserves one entry for a duplicate import', async () => {
    const store = TestBed.inject(MachinesStore);
    await store.load();
    const run = vi.spyOn(api, 'audit').mockResolvedValue({...record, auditMode: 'privileged'});
    await store.audit(machine.id, 'privileged');
    expect(run).toHaveBeenCalledWith(machine.id, 'privileged');
    const imported = vi.spyOn(api, 'importReport').mockResolvedValue({...record, duplicate: true});
    await store.importReport(machine.id, {size: 2, text: async () => '{}'} as File);
    expect(imported).toHaveBeenCalled();
    expect(store.history().length).toBe(1);
    expect(store.history()[0].duplicate).toBeUndefined();
  });

  it('does not invent a report when the backend fails', async () => {
    const store = TestBed.inject(MachinesStore);
    await store.load();
    vi.spyOn(api, 'audit').mockRejectedValue(new Error('SSH failed'));
    await store.audit(machine.id);
    expect(store.history().length).toBe(0);
    expect(store.machines()[0].auditing).toBe(false);
  });
});
