import { AuditRecord } from './machine.model';
import { RISK_ORDER, gradeLabelOf } from './scoring';

export function toJson(r: AuditRecord): string {
  return JSON.stringify(r, null, 2);
}

export function toMarkdown(r: AuditRecord): string {
  const todo = r.controls
    .filter(c => c.status !== 'OK')
    .sort((a, b) => RISK_ORDER[a.risk] - RISK_ORDER[b.risk]);
  const passed = r.controls.filter(c => c.status === 'OK');

  const lines: string[] = [
    `# LinuxGuard audit report: ${r.machineName}`,
    '',
    `- Date: ${new Date(r.date).toLocaleString()}`,
    `- Security score: ${r.score}/100 (${gradeLabelOf(r.score)})`,
    `- Result: ${r.ok} OK, ${r.warn} WARN, ${r.unverifiable} UNVERIFIABLE`,
    '',
    '> Read-only audit. No system file was modified.',
    '',
    '## Actions to take',
    '',
  ];

  if (todo.length === 0) lines.push('Nothing to do: every control passed.', '');
  todo.forEach((c, i) => {
    lines.push(
      `### ${i + 1}. [${c.risk}] ${c.id}: ${c.title}`,
      '',
      `- Status: ${c.status}`,
      `- Finding: ${c.finding}`,
      `- Recommendation: ${c.recommendation}`,
      `- Evidence: \`${c.evidence}\``,
      '',
    );
  });

  lines.push('## Controls without issue', '', '| ID | Control | Evidence |', '|---|---|---|');
  passed.forEach(c => lines.push(`| ${c.id} | ${c.title} | \`${c.evidence}\` |`));
  lines.push('');
  return lines.join('\n');
}

export function fileBase(r: AuditRecord): string {
  const slug = r.machineName.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  return `linuxguard-${slug}-${r.date.slice(0, 10)}`;
}

export function download(filename: string, content: string, mime: string): void {
  const url = URL.createObjectURL(new Blob([content], { type: mime }));
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  a.click();
  URL.revokeObjectURL(url);
}
