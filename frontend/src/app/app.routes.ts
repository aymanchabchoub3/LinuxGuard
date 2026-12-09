import { Routes } from '@angular/router';

export const routes: Routes = [
  { path: '', pathMatch: 'full', redirectTo: 'overview' },
  {
    path: 'overview',
    loadComponent: () => import('./pages/overview/overview').then(m => m.Overview),
  },
  {
    path: 'machines',
    loadComponent: () => import('./pages/machines/machines').then(m => m.Machines),
  },
  {
    path: 'history',
    loadComponent: () =>
      import('./pages/audit-history/audit-history').then(m => m.AuditHistory),
  },
  {
    path: 'history/:id',
    loadComponent: () =>
      import('./pages/audit-detail/audit-detail').then(m => m.AuditDetail),
  },
  {
    path: 'compare',
    loadComponent: () => import('./pages/compare/compare').then(m => m.Compare),
  },
  {
    path: '**',
    loadComponent: () => import('./pages/not-found/not-found').then(m => m.NotFound),
  },
];
