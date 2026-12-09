import { Component, inject, signal } from '@angular/core';
import { MachinesStore } from '../../core/machines.store';
import { Machine } from '../../core/machine.model';
import { AddVmDialog } from '../../components/add-vm-dialog/add-vm-dialog';
import { ConfirmDialog } from '../../components/confirm-dialog/confirm-dialog';

@Component({
  selector: 'app-machines',
  imports: [AddVmDialog, ConfirmDialog],
  templateUrl: './machines.html',
  styleUrl: './machines.scss',
})
export class Machines {
  readonly store = inject(MachinesStore);
  readonly dialogOpen = signal(false);
  readonly pendingDelete = signal<Machine | null>(null);

  confirmDelete(): void {
    const m = this.pendingDelete();
    if (m) this.store.remove(m.id);
    this.pendingDelete.set(null);
  }
}
