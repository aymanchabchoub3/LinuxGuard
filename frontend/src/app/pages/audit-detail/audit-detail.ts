import { Component, computed, inject, input, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';
import { ControlModule, ControlStatus, Risk } from '../../core/machine.model';
import { RISK_ORDER, gradeOf } from '../../core/scoring';
import { download, fileBase, toJson, toMarkdown } from '../../core/report-export';
import { ToastService } from '../../core/toast.service';
import { Icon } from '../../shared/icon';
import { PageHeader } from '../../shared/page-header';
import { RiskBadge } from '../../shared/risk-badge';
import { ScoreRing } from '../../shared/score-ring';
import { StatusBadge } from '../../shared/status-badge';

const STATUS_ORDER: Record<ControlStatus, number> = { WARN: 0, UNVERIFIABLE: 1, OK: 2 };

@Component({
  selector: 'app-audit-detail',
  imports: [RouterLink, DatePipe, Icon, PageHeader, RiskBadge, ScoreRing, StatusBadge],
  templateUrl: './audit-detail.html',
  styleUrl: './audit-detail.scss',
})
export class AuditDetail {
  private readonly store = inject(MachinesStore);
  private readonly toast = inject(ToastService);

  readonly id = input.required<string>();

  readonly statuses = ['ALL', 'WARN', 'UNVERIFIABLE', 'OK'] as const;
  readonly modules = ['ALL', 'users', 'network', 'ssh', 'firewall'] as const;
  readonly statusFilter = signal<'ALL' | ControlStatus>('ALL');
  readonly moduleFilter = signal<'ALL' | ControlModule>('ALL');

  readonly record = computed(() => this.store.history().find(r => r.id === this.id()));
  readonly grade = computed(() => gradeOf(this.record()?.score ?? 0));

  readonly riskCounts = computed(() => {
    const warns = (this.record()?.controls ?? []).filter(c => c.status === 'WARN');
    const risks: Risk[] = ['HIGH', 'MEDIUM', 'LOW'];
    return risks.map(risk => ({ risk, count: warns.filter(c => c.risk === risk).length }));
  });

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

  exportJson(): void {
    const r = this.record();
    if (!r) return;
    download(`${fileBase(r)}.json`, toJson(r), 'application/json');
    this.toast.show('JSON report downloaded', 'success');
  }

  exportMarkdown(): void {
    const r = this.record();
    if (!r) return;
    download(`${fileBase(r)}.md`, toMarkdown(r), 'text/markdown');
    this.toast.show('Markdown report downloaded', 'success');
  }

  print(): void {
    window.print();
  }
}
