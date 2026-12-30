import { Injectable, computed, inject, signal } from '@angular/core';
import { AuditMode, AuditRecord, Machine } from './machine.model';
import { api, MachineInput } from './api';
import { gradeLabelOf } from './scoring';
import { ToastService } from './toast.service';

@Injectable({ providedIn: 'root' })
export class MachinesStore {
  private readonly toast = inject(ToastService);
  readonly machines = signal<Machine[]>([]);
  readonly history = signal<AuditRecord[]>([]);
  readonly selectedIds = signal<string[]>([]);
  readonly selectedCount = computed(() => this.selectedIds().length);
  readonly loading = signal(true);
  readonly error = signal('');
  readonly busy = computed(() => this.machines().some(m => m.auditing));

  readonly latestByMachine = computed(() => {
    const map = new Map<string, AuditRecord>();
    for (const r of this.history()) if (!map.has(r.machineId)) map.set(r.machineId, r);
    return map;
  });

  readonly latestCompleteByMachine = computed(() => {
    const map = new Map<string, AuditRecord>();
    for (const r of this.history())
      if (r.unverifiable === 0 && !map.has(r.machineId)) map.set(r.machineId, r);
    return map;
  });

  readonly latest = computed(() =>
    this.machines().map(m => this.latestByMachine().get(m.id)).filter((r): r is AuditRecord => !!r),
  );

  constructor() { void this.load(); }

  private message(error: unknown): string {
    return error instanceof Error ? error.message : String(error);
  }

  async load(): Promise<void> {
    this.loading.set(true);
    this.error.set('');
    try {
      const data = await api.state();
      this.machines.set(data.machines);
      this.history.set(data.history);
    } catch (e) {
      this.error.set(this.message(e));
    } finally {
      this.loading.set(false);
    }
  }

  toggle(id: string): void {
    this.selectedIds.update(ids => ids.includes(id) ? ids.filter(i => i !== id) : [...ids, id]);
  }

  setSelection(ids: string[]): void { this.selectedIds.set(ids); }

  async add(data: MachineInput): Promise<boolean> {
    try {
      const machine = await api.add(data);
      this.machines.update(list => [...list, machine]);
      this.toast.show(`${machine.name} registered`, 'success');
      return true;
    } catch (e) {
      this.toast.show(this.message(e), 'error', 7000);
      return false;
    }
  }

  async remove(id: string): Promise<void> {
    const machine = this.machines().find(m => m.id === id);
    if (!machine || machine.auditing) return;
    try {
      await api.remove(id);
      this.machines.update(list => list.filter(m => m.id !== id));
      this.selectedIds.update(ids => ids.filter(i => i !== id));
      this.toast.show(`${machine.name} removed`, 'info');
    } catch (e) { this.toast.show(this.message(e), 'error', 7000); }
  }

  async clearHistory(): Promise<void> {
    if (this.busy()) return;
    try {
      await api.clear();
      this.history.set([]);
      this.toast.show('Audit history cleared', 'info');
    } catch (e) { this.toast.show(this.message(e), 'error', 7000); }
  }

  private patch(id: string, changes: Partial<Machine>): void {
    this.machines.update(list => list.map(m => m.id === id ? {...m, ...changes} : m));
  }

  async testSsh(id: string, silent = false): Promise<void> {
    const machine = this.machines().find(m => m.id === id);
    if (!machine || machine.sshStatus === 'testing') return;
    this.patch(id, {sshStatus: 'testing'});
    try {
      await api.test(id);
      this.patch(id, {sshStatus: 'online'});
      if (!silent) this.toast.show(`${machine.name}: connection ready`, 'success');
    } catch (e) {
      this.patch(id, {sshStatus: 'offline'});
      if (!silent) this.toast.show(`${machine.name}: ${this.message(e)}`, 'error', 7000);
    }
  }

  private addRecord(record: AuditRecord): void {
    const {duplicate, ...saved} = record;
    this.history.update(h => [saved, ...h.filter(r => r.id !== saved.id)].sort((a,b) => b.date.localeCompare(a.date)));
    if (duplicate) {
      this.toast.show('Report already in history — no duplicate created.', 'info');
      return;
    }
    const latest = this.latestByMachine().get(saved.machineId);
    const note = latest?.id !== saved.id ? ' · Older report, view in history' : '';
    this.toast.show(`${saved.machineName}: score ${saved.score}/100 (${gradeLabelOf(saved.score)}) · ${saved.ok + saved.warn}/${saved.controls.length} verified${note}`, 'success', 6000);
  }

  async audit(id: string, mode: AuditMode = 'standard'): Promise<void> {
    const machine = this.machines().find(m => m.id === id);
    if (!machine || machine.auditing) return;
    this.patch(id, {auditing: true});
    try {
      this.addRecord(await api.audit(id, mode));
      this.patch(id, {sshStatus: 'online'});
    } catch (e) {
      this.toast.show(`${machine.name}: ${this.message(e)}`, 'error', 8000);
    } finally {
      this.patch(id, {auditing: false});
    }
  }

  async importReport(id: string, file: File): Promise<void> {
    if (file.size > 2_000_000) { this.toast.show('Report too large', 'error'); return; }
    const machine = this.machines().find(m => m.id === id);
    if (!machine || machine.auditing) return;
    this.patch(id, {auditing: true});
    try { this.addRecord(await api.importReport(id, JSON.parse(await file.text()))); }
    catch (e) { this.toast.show(this.message(e), 'error', 8000); }
    finally { this.patch(id, {auditing: false}); }
  }

  async auditSelected(): Promise<void> {
    for (const id of this.selectedIds()) await this.audit(id);
  }
  async auditAll(): Promise<void> {
    for (const m of this.machines()) await this.audit(m.id);
  }
  refresh(): void {
    this.machines().forEach(m => void this.testSsh(m.id, true));
    this.toast.show('Refreshing connection status…', 'info');
  }
}
