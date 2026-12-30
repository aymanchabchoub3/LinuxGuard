import { AuditRecord } from './machine.model';
import { fakeControls } from './fake-audit';
import { fileBase, toJson, toMarkdown } from './report-export';
import { scoreOf } from './scoring';

function record(): AuditRecord {
  const controls = fakeControls(true);
  return {
    id: 'r1', machineId: 'vm-b', machineName: 'VM-B-Risky', date: '2026-11-29T18:00:00.000Z',
    ok: 4, warn: 7, unverifiable: 1, score: scoreOf(controls), controls,
  };
}

describe('report export', () => {
  it('markdown starts with the actions, highest risk first', () => {
    const md = toMarkdown(record());
    expect(md).toContain('# LinuxGuard audit report: VM-B-Risky');
    expect(md).toContain('38/100 (Critical)');
    expect(md.indexOf('[HIGH]')).toBeLessThan(md.indexOf('[LOW]'));
  });

  it('json round-trips', () => {
    const raw = JSON.parse(toJson(record()));
    expect(raw.machineName).toBe('VM-B-Risky');
    expect(raw.tool).toBe('LinuxGuard');
    expect(raw.generated_at).toBe(record().date);
    expect(raw.summary.unverifiable).toBe(1);
  });

  it('builds a safe file name', () => {
    expect(fileBase(record())).toBe('linuxguard-vm-b-risky-2026-11-29');
  });
});
