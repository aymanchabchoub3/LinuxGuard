import { Component, computed, input } from '@angular/core';
import { gradeOf } from '../core/scoring';

@Component({
  selector: 'app-score-ring',
  template: `
    <div class="ring" [style.width.px]="size()" [style.height.px]="size()" role="img"
         [attr.aria-label]="'Security score ' + score() + ' out of 100, ' + grade().label">
      <svg viewBox="0 0 40 40" aria-hidden="true">
        <circle cx="20" cy="20" r="16" class="track" />
        <circle cx="20" cy="20" r="16" class="value" transform="rotate(-90 20 20)"
                [style.stroke]="grade().color"
                [attr.stroke-dasharray]="dash() + ' ' + circumference" />
      </svg>
      <span class="num" [style.font-size.px]="size() * 0.3">{{ score() }}</span>
    </div>
  `,
  styles: `
    :host { display: inline-flex; flex: none; }
    .ring { position: relative; }
    svg { width: 100%; height: 100%; }
    circle { fill: none; stroke-width: 4; }
    .track { stroke: var(--border); }
    .value { stroke-linecap: round; transition: stroke-dasharray 0.4s ease; }
    .num {
      position: absolute; inset: 0; display: grid; place-items: center;
      font-weight: 700; font-variant-numeric: tabular-nums;
    }
  `,
})
export class ScoreRing {
  readonly score = input.required<number>();
  readonly size = input(64);

  readonly circumference = 2 * Math.PI * 16;
  readonly grade = computed(() => gradeOf(this.score()));
  readonly dash = computed(() => (this.score() / 100) * this.circumference);
}
