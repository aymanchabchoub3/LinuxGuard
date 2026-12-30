import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';
import { Machine, SshStatus } from '../../core/machine.model';
import { TimeAgoPipe } from '../../core/time-ago.pipe';
import { AddVmDialog } from '../../components/add-vm-dialog/add-vm-dialog';
import { ConfirmDialog } from '../../components/confirm-dialog/confirm-dialog';
import { Icon } from '../../shared/icon';
import { PageHeader } from '../../shared/page-header';
import { ScoreRing } from '../../shared/score-ring';

@Component({
  selector: 'app-machines',
  imports: [RouterLink, TimeAgoPipe, AddVmDialog, ConfirmDialog, Icon, PageHeader, ScoreRing],
  templateUrl: './machines.html',
  styleUrl: './machines.scss',
})
export class Machines {
  readonly store = inject(MachinesStore);
  readonly dialogOpen = signal(false);
  readonly pendingPrivilege = signal<Machine | null>(null);
  readonly pendingDelete = signal<Machine | null>(null);
  readonly query = signal('');

  readonly sshLabels: Record<SshStatus, string> = {
    unknown: 'Not tested', testing: 'Testing…', online: 'Online', offline: 'Offline',
  };

  readonly filtered = computed(() => {
    const q = this.query().trim().toLowerCase();
    if (!q) return this.store.machines();
    return this.store.machines().filter(m =>
      [m.name, m.host, m.username, String(m.port)].some(v => v.toLowerCase().includes(q)),
    );
  });

  readonly allSelected = computed(() => {
    const f = this.filtered();
    return f.length > 0 && f.every(m => this.store.selectedIds().includes(m.id));
  });

  onSearch(event: Event): void {
    this.query.set((event.target as HTMLInputElement).value);
  }

  toggleAll(): void {
    this.store.setSelection(this.allSelected() ? [] : this.filtered().map(m => m.id));
  }

  importFile(id: string, event: Event): void {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0];
    if (file) void this.store.importReport(id, file);
    input.value = '';
  }

  confirmPrivilege(): void {
    const m = this.pendingPrivilege();
    this.pendingPrivilege.set(null);
    if (m) void this.store.audit(m.id, 'privileged');
  }

  confirmDelete(): void {
    const m = this.pendingDelete();
    if (m) this.store.remove(m.id);
    this.pendingDelete.set(null);
  }
}
