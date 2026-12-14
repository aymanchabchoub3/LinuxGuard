import { Component, inject, signal } from '@angular/core';
import { RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { Toasts } from './components/toasts/toasts';
import { ThemeService } from './core/theme.service';
import { Icon, IconName } from './shared/icon';

@Component({
  selector: 'app-root',
  imports: [RouterOutlet, RouterLink, RouterLinkActive, Toasts, Icon],
  templateUrl: './app.html',
  styleUrl: './app.scss',
  host: { '(document:keydown.escape)': 'menuOpen.set(false)' },
})
export class App {
  readonly themeService = inject(ThemeService);
  readonly menuOpen = signal(false);

  readonly navItems: { label: string; path: string; icon: IconName }[] = [
    { label: 'Overview', path: '/overview', icon: 'dashboard' },
    { label: 'Machines', path: '/machines', icon: 'server' },
    { label: 'Audit history', path: '/history', icon: 'history' },
    { label: 'Compare', path: '/compare', icon: 'compare' },
  ];
}
