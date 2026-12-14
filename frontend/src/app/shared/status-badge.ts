import { Component, computed, input } from '@angular/core';
import { ControlStatus } from '../core/machine.model';
import { Icon, IconName } from './icon';

@Component({
  selector: 'app-status-badge',
  imports: [Icon],
  template: `
    <span class="badge" [class]="'badge ' + status()">
      <app-icon [name]="icon()" [size]="14" />{{ status() }}
    </span>
  `,
  styles: `
    .badge {
      display: inline-flex; align-items: center; gap: 5px;
      padding: 3px 10px 3px 8px; border-radius: 999px;
      font-size: 12px; font-weight: 700; letter-spacing: 0.02em;
      border: 1px solid currentColor;
      background: color-mix(in srgb, currentColor 12%, transparent);
    }
    .OK { color: var(--accent); }
    .WARN { color: var(--warn); }
    .UNVERIFIABLE { color: var(--muted); }
  `,
})
export class StatusBadge {
  readonly status = input.required<ControlStatus>();
  readonly icon = computed<IconName>(() => {
    const s = this.status();
    return s === 'OK' ? 'check-circle' : s === 'WARN' ? 'alert' : 'help';
  });
}
