import { Component, computed, inject, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';
import { gradeOf } from '../../core/scoring';
import { TimeAgoPipe } from '../../core/time-ago.pipe';
import { ConfirmDialog } from '../../components/confirm-dialog/confirm-dialog';
import { Icon } from '../../shared/icon';
import { PageHeader } from '../../shared/page-header';

@Component({
  selector: 'app-audit-history',
  imports: [RouterLink, DatePipe, TimeAgoPipe, ConfirmDialog, Icon, PageHeader],
  templateUrl: './audit-history.html',
  styleUrl: './audit-history.scss',
})
export class AuditHistory {
  readonly store = inject(MachinesStore);

  readonly machineFilter = signal('');
  readonly privilegeFilter = signal('');
  readonly confirmClear = signal(false);

  readonly machineOptions = computed(() => {
    const seen = new Map<string, string>();
    for (const r of this.store.history()) if (!seen.has(r.machineId)) seen.set(r.machineId, r.machineName);
    return [...seen].map(([id, name]) => ({ id, name }));
  });

  readonly rows = computed(() => {
    const f = this.machineFilter();
    const p = this.privilegeFilter();
    return this.store.history().filter(r => (!f || r.machineId === f) && (!p || r.privileges === p));
  });

  grade(score: number) {
    return gradeOf(score);
  }

  onFilter(event: Event): void {
    this.machineFilter.set((event.target as HTMLSelectElement).value);
  }

  clear(): void {
    this.store.clearHistory();
    this.machineFilter.set('');
    this.privilegeFilter.set('');
    this.confirmClear.set(false);
  }
}
