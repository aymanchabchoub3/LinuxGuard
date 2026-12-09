import { fakeControls } from './fake-audit';

describe('fakeControls', () => {
  it('returns the 12 catalog controls', () => {
    expect(fakeControls(false).length).toBe(12);
  });

  it('hardened machine has a single warning (SSH-002)', () => {
    const warns = fakeControls(false).filter(c => c.status === 'WARN');
    expect(warns.map(c => c.id)).toEqual(['SSH-002']);
  });

  it('risky machine has 7 warnings and 1 unverifiable control', () => {
    const c = fakeControls(true);
    expect(c.filter(x => x.status === 'WARN').length).toBe(7);
    expect(c.filter(x => x.status === 'UNVERIFIABLE').length).toBe(1);
  });
});
