import { Component, inject, output, signal } from '@angular/core';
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
  readonly saving = signal(false);
  readonly mode = signal<"local" | "ssh">("local");

  readonly form = this.fb.nonNullable.group({
    name: ['', [Validators.required, Validators.maxLength(40)]],
    host: ['', [Validators.required, Validators.pattern(/^[A-Za-z0-9.:-]+$/)]],
    username: ['', [Validators.required, Validators.pattern(/^[a-z_][a-z0-9_-]*$/)]],
    keyPath: [''],
    port: [22, [Validators.required, Validators.min(1), Validators.max(65535)]],
  });

  setMode(mode: "local" | "ssh"): void {
    this.mode.set(mode);
    for (const c of [this.form.controls.host, this.form.controls.username, this.form.controls.port, this.form.controls.keyPath]) {
      mode === "local" ? c.disable() : c.enable();
    }
  }

  constructor() { this.setMode("local"); }

  async submit(): Promise<void> {
    if (this.form.invalid || this.saving()) {
      this.form.markAllAsTouched();
      return;
    }
    this.saving.set(true);
    try {
      if (await this.store.add({...this.form.getRawValue(), mode: this.mode()})) this.closed.emit();
    } finally { this.saving.set(false); }
  }
}
