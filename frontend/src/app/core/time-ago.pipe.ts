import { Pipe, PipeTransform } from '@angular/core';

/** "5 minutes ago", "yesterday"... Impure so it stays fresh between renders. */
@Pipe({ name: 'timeAgo', pure: false })
export class TimeAgoPipe implements PipeTransform {
  private readonly rtf = new Intl.RelativeTimeFormat('en', { numeric: 'auto' });

  transform(iso: string): string {
    const diff = Math.round((new Date(iso).getTime() - Date.now()) / 1000);
    const abs = Math.abs(diff);
    if (abs < 45) return 'just now';
    if (abs < 3600) return this.rtf.format(Math.round(diff / 60), 'minute');
    if (abs < 86400) return this.rtf.format(Math.round(diff / 3600), 'hour');
    return this.rtf.format(Math.round(diff / 86400), 'day');
  }
}
