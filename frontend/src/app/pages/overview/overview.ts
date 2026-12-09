import { Component, computed, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';

@Component({
  selector: 'app-overview',
  imports: [RouterLink],
  templateUrl: './overview.html',
  styleUrl: './overview.scss',
})
export class Overview {
  readonly store = inject(MachinesStore);

  readonly total = computed(() => this.store.machines().length);
  readonly online = computed(
    () => this.store.machines().filter(m => m.sshStatus === 'online').length,
  );
  readonly audited = computed(
    () => this.store.machines().filter(m => m.lastAudit).length,
  );
  readonly totalWarn = computed(() =>
    this.store.machines().reduce((sum, m) => sum + (m.lastAudit?.warn ?? 0), 0),
  );
  readonly recent = computed(() => this.store.history().slice(0, 5));

  readonly circumference = 2 * Math.PI * 54;

  readonly donut = computed(() => {
    const last = this.store.machines().map(m => m.lastAudit);
    const sum = (key: 'ok' | 'warn' | 'unverifiable') =>
      last.reduce((s, a) => s + (a?.[key] ?? 0), 0);
    const parts = [
      { label: 'OK', value: sum('ok'), color: 'var(--accent)' },
      { label: 'WARN', value: sum('warn'), color: 'var(--warn)' },
      { label: 'UNVERIFIABLE', value: sum('unverifiable'), color: 'var(--muted)' },
    ];
    const total = parts.reduce((s, p) => s + p.value, 0);
    let used = 0;
    const segments = parts.map(p => {
      const len = total ? (p.value / total) * this.circumference : 0;
      const seg = { ...p, len, offset: -used };
      used += len;
      return seg;
    });
    return { total, segments };
  });

  readonly trend = computed(() => {
    const items = this.store.history().slice(0, 10).reverse();
    const max = Math.max(1, ...items.map(r => r.warn));
    return items.map((r, i) => {
      const h = (r.warn / max) * 90;
      return {
        x: i * 36 + 4, y: 110 - h, h, warn: r.warn,
        tip: `${r.machineName} · ${r.date}: ${r.warn} WARN`,
      };
    });
  });
}
