import { Component, computed, inject, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { MachinesStore } from '../../core/machines.store';
import { ControlStatus, Risk } from '../../core/machine.model';
import { RISK_ORDER } from '../../core/scoring';
import { Icon } from '../../shared/icon';
import { PageHeader } from '../../shared/page-header';
import { RiskBadge } from '../../shared/risk-badge';
import { ScoreRing } from '../../shared/score-ring';

type Change = 'improved' | 'regressed' | 'uncertain' | 'same';
// Lower is better.
const RANK: Record<ControlStatus, number> = { OK: 0, UNVERIFIABLE: 1, WARN: 2 };
const CHANGE_ORDER: Record<Change, number> = { regressed: 0, uncertain: 1, improved: 2, same: 3 };

interface Row {
  id: string;
  title: string;
  risk: Risk;
  before: ControlStatus | null;
  after: ControlStatus;
  change: Change;
}

@Component({
  selector: 'app-compare',
  imports: [DatePipe, Icon, PageHeader, RiskBadge, ScoreRing],
  templateUrl: './compare.html',
  styleUrl: './compare.scss',
})
export class Compare {
  readonly store = inject(MachinesStore);

  readonly beforeId = signal('');
  readonly afterId = signal('');
  readonly showSame = signal(false);

  readonly before = computed(() => this.store.history().find(r => r.id === this.beforeId()));
  readonly after = computed(() => this.store.history().find(r => r.id === this.afterId()));

  readonly delta = computed(() => {
    const b = this.before();
    const a = this.after();
    return b && a ? a.score - b.score : 0;
  });

  readonly rows = computed<Row[]>(() => {
    const b = this.before();
    const a = this.after();
    if (!b || !a) return [];
    const old = new Map(b.controls.map(c => [c.id, c.status]));
    return a.controls
      .map(c => {
        const prev = old.get(c.id) ?? null;
        const diff = prev === null ? 0 : RANK[c.status] - RANK[prev];
        const change: Change = prev === c.status ? 'same' : prev === null || prev === 'UNVERIFIABLE' || c.status === 'UNVERIFIABLE' ? 'uncertain' : diff < 0 ? 'improved' : 'regressed';
        return { id: c.id, title: c.title, risk: c.risk, before: prev, after: c.status, change };
      })
      .sort((x, y) => CHANGE_ORDER[x.change] - CHANGE_ORDER[y.change] || RISK_ORDER[x.risk] - RISK_ORDER[y.risk]);
  });

  readonly counts = computed(() => ({
    improved: this.rows().filter(r => r.change === 'improved').length,
    regressed: this.rows().filter(r => r.change === 'regressed').length,
    uncertain: this.rows().filter(r => r.change === 'uncertain').length,
    same: this.rows().filter(r => r.change === 'same').length,
  }));

  readonly visible = computed(() =>
    this.showSame() ? this.rows() : this.rows().filter(r => r.change !== 'same'),
  );

  /** The previous audit of the machine that was audited last. */
  private readonly lastPair = computed(() => {
    const h = this.store.history();
    const last = h[0];
    if (!last) return null;
    const prev = h.find((r, i) => i > 0 && r.machineId === last.machineId);
    return prev ? { before: prev.id, after: last.id } : null;
  });
  readonly canAuto = computed(() => this.lastPair() !== null);

  autoSelect(): void {
    const p = this.lastPair();
    if (!p) return;
    this.beforeId.set(p.before);
    this.afterId.set(p.after);
  }

  onBefore(e: Event): void { this.beforeId.set((e.target as HTMLSelectElement).value); }
  onAfter(e: Event): void { this.afterId.set((e.target as HTMLSelectElement).value); }
}
