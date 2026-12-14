import { Injectable, computed, effect, inject, signal } from '@angular/core';
import { AuditRecord, ControlStatus, Machine } from './machine.model';
import { fakeControls } from './fake-audit';
import { scoreOf, gradeLabelOf } from './scoring';
import { ToastService } from './toast.service';

const KEY = 'linuxguard.v3';

interface Saved { machines: Machine[]; history: AuditRecord[]; }

const DEFAULT_MACHINES: Machine[] = [
  {
    id: 'vm-a', name: 'VM-A-Hardened', host: 'localhost', port: 2222,
    username: 'vboxuser', keyPath: 'C:\\Users\\user\\.ssh\\linuxguard_lab',
    sshStatus: 'unknown', auditing: false,
  },
  {
    id: 'vm-b', name: 'VM-B-Risky', host: 'localhost', port: 2223,
    username: 'vboxuser', keyPath: 'C:\\Users\\user\\.ssh\\linuxguard_lab',
    sshStatus: 'unknown', auditing: false,
  },
];

function load(): Saved | null {
  try {
    const raw = localStorage.getItem(KEY);
    return raw ? (JSON.parse(raw) as Saved) : null;
  } catch {
    return null;
  }
}

@Injectable({ providedIn: 'root' })
export class MachinesStore {
  private readonly toast = inject(ToastService);
  private readonly saved = load();

  // Connection states are not restored: they must be re-tested after a reload.
  readonly machines = signal<Machine[]>(
    this.saved
      ? this.saved.machines.map(m => ({ ...m, sshStatus: 'unknown', auditing: false }))
      : DEFAULT_MACHINES,
  );
  /** Newest first. */
  readonly history = signal<AuditRecord[]>(this.saved?.history ?? []);
  readonly selectedIds = signal<string[]>([]);
  readonly selectedCount = computed(() => this.selectedIds().length);

  /** Latest audit of each machine, keyed by machine id. */
  readonly latestByMachine = computed(() => {
    const map = new Map<string, AuditRecord>();
    for (const r of this.history()) if (!map.has(r.machineId)) map.set(r.machineId, r);
    return map;
  });

  /** Latest audit of every registered machine that has been audited. */
  readonly latest = computed(() =>
    this.machines()
      .map(m => this.latestByMachine().get(m.id))
      .filter((r): r is AuditRecord => !!r),
  );

  constructor() {
    effect(() => {
      const data: Saved = { machines: this.machines(), history: this.history() };
      try {
        localStorage.setItem(KEY, JSON.stringify(data));
      } catch {
        /* storage full or blocked: the app still works, just without saving */
      }
    });
  }

  toggle(id: string): void {
    this.selectedIds.update(ids =>
      ids.includes(id) ? ids.filter(i => i !== id) : [...ids, id],
    );
  }

  setSelection(ids: string[]): void {
    this.selectedIds.set(ids);
  }

  add(data: Pick<Machine, 'name' | 'host' | 'port' | 'username' | 'keyPath'>): void {
    this.machines.update(list => [
      ...list,
      { ...data, id: crypto.randomUUID(), sshStatus: 'unknown', auditing: false },
    ]);
    this.toast.show(`${data.name} registered`, 'success');
  }

  remove(id: string): void {
    const name = this.machines().find(m => m.id === id)?.name ?? 'Machine';
    this.machines.update(list => list.filter(m => m.id !== id));
    this.selectedIds.update(ids => ids.filter(i => i !== id));
    this.toast.show(`${name} removed`, 'info');
  }

  clearHistory(): void {
    this.history.set([]);
    this.toast.show('Audit history cleared', 'info');
  }

  private patch(id: string, changes: Partial<Machine>): void {
    this.machines.update(list =>
      list.map(m => (m.id === id ? { ...m, ...changes } : m)),
    );
  }

  // SIMULATED: replaced by a real SSH call once the backend exists
  testSsh(id: string, silent = false): void {
    const name = this.machines().find(m => m.id === id)?.name ?? 'Machine';
    this.patch(id, { sshStatus: 'testing' });
    setTimeout(() => {
      this.patch(id, { sshStatus: 'online' });
      if (!silent) this.toast.show(`${name}: SSH online`, 'success');
    }, 900);
  }

  // SIMULATED: replaced by a real audit once the backend exists
  audit(id: string): void {
    const machine = this.machines().find(m => m.id === id);
    if (!machine || machine.auditing) return;

    this.patch(id, { auditing: true });
    setTimeout(() => {
      const controls = fakeControls(id === 'vm-b');
      const count = (s: ControlStatus) => controls.filter(c => c.status === s).length;
      const score = scoreOf(controls);
      const record: AuditRecord = {
        id: crypto.randomUUID(),
        machineId: id,
        machineName: machine.name,
        date: new Date().toISOString(),
        ok: count('OK'),
        warn: count('WARN'),
        unverifiable: count('UNVERIFIABLE'),
        score,
        controls,
      };
      this.patch(id, { auditing: false });
      this.history.update(h => [record, ...h]);
      this.toast.show(`${machine.name}: score ${score}/100 (${gradeLabelOf(score)})`, 'success');
    }, 1500);
  }

  auditSelected(): void {
    this.selectedIds().forEach(id => this.audit(id));
  }

  auditAll(): void {
    this.machines().forEach(m => this.audit(m.id));
  }

  refresh(): void {
    this.machines().forEach(m => this.testSsh(m.id, true));
    this.toast.show('Refreshing SSH status…', 'info');
  }
}
