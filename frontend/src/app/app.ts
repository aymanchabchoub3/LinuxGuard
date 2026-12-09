import { Component, inject } from '@angular/core';
import { RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { Toasts } from './components/toasts/toasts';
import { ThemeService } from './core/theme.service';

@Component({
  selector: 'app-root',
  imports: [RouterOutlet, RouterLink, RouterLinkActive, Toasts],
  templateUrl: './app.html',
  styleUrl: './app.scss',
})
export class App {
  readonly themeService = inject(ThemeService);
  readonly navItems = [
    { label: 'Overview', path: '/overview' },
    { label: 'Machines', path: '/machines' },
    { label: 'Audit history', path: '/history' },
    { label: 'Compare', path: '/compare' },
  ];
}
