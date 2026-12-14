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
    expect(JSON.parse(toJson(record())).machineName).toBe('VM-B-Risky');
  });

  it('builds a safe file name', () => {
    expect(fileBase(record())).toBe('linuxguard-vm-b-risky-2026-11-29');
  });
});
