import { Component, inject, output } from '@angular/core';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { MachinesStore } from '../../core/machines.store';

@Component({
  selector: 'app-add-vm-dialog',
  imports: [ReactiveFormsModule],
  templateUrl: './add-vm-dialog.html',
  styleUrl: './add-vm-dialog.scss',
  host: { '(document:keydown.escape)': 'closed.emit()' },
})
export class AddVmDialog {
  private readonly fb = inject(FormBuilder);
  private readonly store = inject(MachinesStore);

  readonly closed = output<void>();

  readonly form = this.fb.nonNullable.group({
    name: ['', [Validators.required, Validators.maxLength(40)]],
    host: ['', [Validators.required, Validators.pattern(/^[A-Za-z0-9.:-]+$/)]],
    username: ['', [Validators.required, Validators.pattern(/^[a-z_][a-z0-9_-]*$/)]],
    keyPath: ['', Validators.required],
    port: [22, [Validators.required, Validators.min(1), Validators.max(65535)]],
  });

  submit(): void {
    if (this.form.invalid) {
      this.form.markAllAsTouched();
      return;
    }
    this.store.add(this.form.getRawValue());
    this.closed.emit();
  }
}
