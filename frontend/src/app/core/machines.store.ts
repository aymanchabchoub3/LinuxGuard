import { Injectable, computed, effect, inject, signal } from '@angular/core';
import { AuditRecord, ControlStatus, Machine } from './machine.model';
import { fakeControls } from './fake-audit';
import { ToastService } from './toast.service';

const KEY = 'linuxguard.v2';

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
  readonly history = signal<AuditRecord[]>(this.saved?.history ?? []);
  readonly selectedIds = signal<string[]>([]);
  readonly selectedCount = computed(() => this.selectedIds().length);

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
    if (!machine) return;

    this.patch(id, { auditing: true });
    setTimeout(() => {
      const controls = fakeControls(id === 'vm-b');
      const count = (s: ControlStatus) => controls.filter(c => c.status === s).length;
      const summary = {
        date: new Date().toLocaleString(),
        ok: count('OK'),
        warn: count('WARN'),
        unverifiable: count('UNVERIFIABLE'),
      };
      this.patch(id, { auditing: false, lastAudit: summary });
      this.history.update(h => [
        { id: crypto.randomUUID(), machineId: id, machineName: machine.name, ...summary, controls },
        ...h,
      ]);
      this.toast.show(`Audit finished: ${machine.name}`, 'success');
    }, 1500);
  }

  auditSelected(): void {
    this.selectedIds().forEach(id => this.audit(id));
  }

  refresh(): void {
    this.machines().forEach(m => this.testSsh(m.id, true));
    this.toast.show('Refreshing SSH status…', 'info');
  }
}
