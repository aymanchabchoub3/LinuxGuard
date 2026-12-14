import { fakeControls } from './fake-audit';
import { gradeOf, scoreOf } from './scoring';

describe('scoring', () => {
  it('scores the hardened VM 94 (one MEDIUM warning)', () => {
    expect(scoreOf(fakeControls(false))).toBe(94);
  });

  it('scores the risky VM 38', () => {
    expect(scoreOf(fakeControls(true))).toBe(38);
  });

  it('never goes below 0', () => {
    const bad = fakeControls(true).map(c => ({ ...c, status: 'WARN' as const, risk: 'HIGH' as const }));
    expect(scoreOf(bad)).toBe(0);
  });

  it('maps scores to grades', () => {
    expect(gradeOf(94).label).toBe('Good');
    expect(gradeOf(75).label).toBe('Fair');
    expect(gradeOf(55).label).toBe('Poor');
    expect(gradeOf(38).label).toBe('Critical');
  });
});
