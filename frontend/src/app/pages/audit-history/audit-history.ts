import { Component, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MachinesStore } from '../../core/machines.store';

@Component({
  selector: 'app-audit-history',
  imports: [RouterLink],
  templateUrl: './audit-history.html',
  styleUrl: './audit-history.scss',
})
export class AuditHistory {
  readonly store = inject(MachinesStore);
}
