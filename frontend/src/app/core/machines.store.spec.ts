import { TestBed } from '@angular/core/testing';
import { AuditRecord } from './machine.model';
import { MachinesStore } from './machines.store';

describe('MachinesStore', () => {
  beforeEach(() => localStorage.clear());

  it('adds and removes a machine', () => {
    const store = TestBed.inject(MachinesStore);
    const before = store.machines().length;
    store.add({ name: 'Test', host: 'localhost', port: 2224, username: 'user', keyPath: 'k' });
    expect(store.machines().length).toBe(before + 1);
    store.remove(store.machines().at(-1)!.id);
    expect(store.machines().length).toBe(before);
  });

  it('keeps the newest audit of each machine', () => {
    const store = TestBed.inject(MachinesStore);
    const mk = (id: string, score: number): AuditRecord => ({
      id, machineId: 'vm-a', machineName: 'VM-A-Hardened', date: new Date().toISOString(),
      ok: 0, warn: 0, unverifiable: 0, score, controls: [],
    });
    store.history.set([mk('new', 90), mk('old', 50)]);
    expect(store.latestByMachine().get('vm-a')?.id).toBe('new');
    expect(store.latest().length).toBe(1);
  });
});
