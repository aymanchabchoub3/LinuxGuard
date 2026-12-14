import { Component, input } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Icon } from './icon';

@Component({
  selector: 'app-page-header',
  imports: [RouterLink, Icon],
  template: `
    @if (backLink()) {
      <a class="back no-print" [routerLink]="backLink()">
        <app-icon name="arrow-left" [size]="16" /> {{ backLabel() }}
      </a>
    }
    <div class="head">
      <div class="titles">
        <p class="eyebrow">{{ eyebrow() }}</p>
        <h1>{{ title() }}</h1>
        @if (subtitle()) { <p class="subtitle">{{ subtitle() }}</p> }
      </div>
      <div class="actions"><ng-content /></div>
    </div>
  `,
  styles: `
    :host { display: block; margin-bottom: 28px; }
    .back {
      display: inline-flex; align-items: center; gap: 6px; margin-bottom: 14px;
      font-size: 14px; color: var(--muted); text-decoration: none;
      &:hover { color: var(--accent); }
    }
    .head { display: flex; flex-wrap: wrap; align-items: flex-end; justify-content: space-between; gap: 16px; }
    .eyebrow { margin-bottom: 6px; font-size: 12px; font-weight: 600; letter-spacing: 0.18em; text-transform: uppercase; color: var(--accent); }
    h1 { font-size: clamp(26px, 3vw, 34px); line-height: 1.15; letter-spacing: -0.02em; }
    .subtitle { margin-top: 8px; max-width: 62ch; color: var(--muted); }
    .actions { display: flex; flex-wrap: wrap; gap: 10px; }
  `,
})
export class PageHeader {
  readonly eyebrow = input('');
  readonly title = input.required<string>();
  readonly subtitle = input('');
  readonly backLink = input('');
  readonly backLabel = input('Back');
}
