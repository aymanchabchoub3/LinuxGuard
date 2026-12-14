import { Component, computed, inject } from '@angular/core';
import { DatePipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';
import { ControlResult, Risk } from '../../core/machine.model';
import { RISK_ORDER, gradeOf } from '../../core/scoring';
import { TimeAgoPipe } from '../../core/time-ago.pipe';
import { Icon } from '../../shared/icon';
import { PageHeader } from '../../shared/page-header';
import { RiskBadge } from '../../shared/risk-badge';
import { ScoreRing } from '../../shared/score-ring';

interface Finding {
  recordId: string;
  machineName: string;
  control: ControlResult;
}

@Component({
  selector: 'app-overview',
  imports: [RouterLink, DatePipe, TimeAgoPipe, Icon, PageHeader, RiskBadge, ScoreRing],
  templateUrl: './overview.html',
  styleUrl: './overview.scss',
})
export class Overview {
  readonly store = inject(MachinesStore);

  readonly total = computed(() => this.store.machines().length);
  readonly online = computed(
    () => this.store.machines().filter(m => m.sshStatus === 'online').length,
  );
  readonly anyAuditing = computed(() => this.store.machines().some(m => m.auditing));

  readonly average = computed(() => {
    const list = this.store.latest();
    if (list.length === 0) return null;
    const score = Math.round(list.reduce((s, r) => s + r.score, 0) / list.length);
    return { score, grade: gradeOf(score) };
  });

  readonly findings = computed<Finding[]>(() =>
    this.store.latest()
      .flatMap(r => r.controls
        .filter(c => c.status === 'WARN')
        .map(control => ({ recordId: r.id, machineName: r.machineName, control })))
      .sort((a, b) => RISK_ORDER[a.control.risk] - RISK_ORDER[b.control.risk]),
  );
  readonly topFindings = computed(() => this.findings().slice(0, 6));
  readonly highCount = computed(() => this.findings().filter(f => f.control.risk === 'HIGH').length);

  readonly riskBars = computed(() => {
    const defs: { risk: Risk; color: string }[] = [
      { risk: 'HIGH', color: 'var(--danger)' },
      { risk: 'MEDIUM', color: 'var(--warn)' },
      { risk: 'LOW', color: 'var(--info)' },
    ];
    const counts = defs.map(d => ({
      ...d,
      count: this.findings().filter(f => f.control.risk === d.risk).length,
    }));
    const max = Math.max(1, ...counts.map(c => c.count));
    return counts.map(c => ({ ...c, pct: (c.count / max) * 100 }));
  });

  readonly circumference = 2 * Math.PI * 54;

  readonly donut = computed(() => {
    const last = this.store.latest();
    const sum = (key: 'ok' | 'warn' | 'unverifiable') => last.reduce((s, a) => s + a[key], 0);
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
    return items.map((r, i) => {
      const h = (r.score / 100) * 90;
      return {
        x: i * 36 + 4, y: 110 - h, h, score: r.score, color: gradeOf(r.score).color,
        tip: `${r.machineName} · ${new Date(r.date).toLocaleString()}: score ${r.score}`,
      };
    });
  });

  readonly recent = computed(() => this.store.history().slice(0, 5));
}
