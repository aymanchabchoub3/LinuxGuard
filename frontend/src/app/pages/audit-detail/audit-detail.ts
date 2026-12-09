import { Component, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';
import { ControlModule, ControlStatus, Risk } from '../../core/machine.model';

const RISK_ORDER: Record<Risk, number> = { HIGH: 0, MEDIUM: 1, LOW: 2, INFO: 3 };
const STATUS_ORDER: Record<ControlStatus, number> = { WARN: 0, UNVERIFIABLE: 1, OK: 2 };

@Component({
  selector: 'app-audit-detail',
  imports: [RouterLink],
  templateUrl: './audit-detail.html',
  styleUrl: './audit-detail.scss',
})
export class AuditDetail {
  private readonly store = inject(MachinesStore);

  readonly id = input.required<string>();

  readonly statuses = ['ALL', 'WARN', 'UNVERIFIABLE', 'OK'] as const;
  readonly modules = ['ALL', 'users', 'network', 'ssh', 'firewall'] as const;
  readonly statusFilter = signal<'ALL' | ControlStatus>('ALL');
  readonly moduleFilter = signal<'ALL' | ControlModule>('ALL');

  readonly record = computed(() => this.store.history().find(r => r.id === this.id()));

  // Problems first (WARN, then UNVERIFIABLE), highest risk first; OK last.
  readonly controls = computed(() => {
    const r = this.record();
    if (!r) return [];
    return r.controls
      .filter(c => this.statusFilter() === 'ALL' || c.status === this.statusFilter())
      .filter(c => this.moduleFilter() === 'ALL' || c.module === this.moduleFilter())
      .sort((a, b) => {
        const aOk = a.status === 'OK' ? 1 : 0;
        const bOk = b.status === 'OK' ? 1 : 0;
        return (
          aOk - bOk ||
          RISK_ORDER[a.risk] - RISK_ORDER[b.risk] ||
          STATUS_ORDER[a.status] - STATUS_ORDER[b.status]
        );
      });
  });

  countOf(status: 'ALL' | ControlStatus): number {
    const r = this.record();
    if (!r) return 0;
    return status === 'ALL' ? r.controls.length : r.controls.filter(c => c.status === status).length;
  }
}
