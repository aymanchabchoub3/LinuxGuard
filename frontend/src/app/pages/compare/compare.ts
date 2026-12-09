import { Component, computed, inject, signal } from '@angular/core';
import { MachinesStore } from '../../core/machines.store';
import { ControlStatus, Risk } from '../../core/machine.model';

type Change = 'improved' | 'regressed' | 'same';
// Lower is better.
const RANK: Record<ControlStatus, number> = { OK: 0, UNVERIFIABLE: 1, WARN: 2 };
const CHANGE_ORDER: Record<Change, number> = { regressed: 0, improved: 1, same: 2 };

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

  readonly rows = computed<Row[]>(() => {
    const b = this.before();
    const a = this.after();
    if (!b || !a) return [];
    const old = new Map(b.controls.map(c => [c.id, c.status]));
    return a.controls
      .map(c => {
        const prev = old.get(c.id) ?? null;
        const diff = prev === null ? 0 : RANK[c.status] - RANK[prev];
        const change: Change = diff < 0 ? 'improved' : diff > 0 ? 'regressed' : 'same';
        return { id: c.id, title: c.title, risk: c.risk, before: prev, after: c.status, change };
      })
      .sort((x, y) => CHANGE_ORDER[x.change] - CHANGE_ORDER[y.change]);
  });

  readonly counts = computed(() => ({
    improved: this.rows().filter(r => r.change === 'improved').length,
    regressed: this.rows().filter(r => r.change === 'regressed').length,
    same: this.rows().filter(r => r.change === 'same').length,
  }));

  readonly visible = computed(() =>
    this.showSame() ? this.rows() : this.rows().filter(r => r.change !== 'same'),
  );
}
