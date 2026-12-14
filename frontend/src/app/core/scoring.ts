import { ControlResult, Risk } from './machine.model';

export const RISK_ORDER: Record<Risk, number> = { HIGH: 0, MEDIUM: 1, LOW: 2, INFO: 3 };

/** Points removed from 100 for a WARN. An UNVERIFIABLE control costs half. */
const PENALTY: Record<Risk, number> = { HIGH: 12, MEDIUM: 6, LOW: 2, INFO: 0 };

export function scoreOf(controls: ControlResult[]): number {
  let penalty = 0;
  for (const c of controls) {
    if (c.status === 'WARN') penalty += PENALTY[c.risk];
    else if (c.status === 'UNVERIFIABLE') penalty += PENALTY[c.risk] / 2;
  }
  return Math.max(0, Math.round(100 - penalty));
}

export interface Grade { label: string; color: string; }

export function gradeOf(score: number): Grade {
  if (score >= 90) return { label: 'Good', color: 'var(--good)' };
  if (score >= 70) return { label: 'Fair', color: 'var(--fair)' };
  if (score >= 50) return { label: 'Poor', color: 'var(--poor)' };
  return { label: 'Critical', color: 'var(--critical)' };
}

export function gradeLabelOf(score: number): string {
  return gradeOf(score).label;
}
