import { Component, input } from '@angular/core';
import { Risk } from '../core/machine.model';

@Component({
  selector: 'app-risk-badge',
  template: `<span class="risk" [class]="'risk ' + risk()" [class.dim]="dim()">{{ risk() }}</span>`,
  styles: `
    .risk {
      display: inline-block; min-width: 64px; text-align: center;
      padding: 2px 8px; border-radius: 6px;
      font-size: 11px; font-weight: 700; letter-spacing: 0.06em;
      color: var(--c); border: 1px solid var(--c);
      background: color-mix(in srgb, var(--c) 12%, transparent);
    }
    .HIGH { --c: var(--danger); }
    .MEDIUM { --c: var(--warn); }
    .LOW { --c: var(--info); }
    .INFO { --c: var(--muted); }
    .dim { opacity: 0.5; }
  `,
})
export class RiskBadge {
  readonly risk = input.required<Risk>();
  readonly dim = input(false);
}
