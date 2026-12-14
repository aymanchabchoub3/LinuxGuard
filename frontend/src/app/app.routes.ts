import { Routes } from '@angular/router';

export const routes: Routes = [
  { path: '', pathMatch: 'full', redirectTo: 'overview' },
  {
    path: 'overview',
    title: 'Overview · LinuxGuard',
    loadComponent: () => import('./pages/overview/overview').then(m => m.Overview),
  },
  {
    path: 'machines',
    title: 'Machines · LinuxGuard',
    loadComponent: () => import('./pages/machines/machines').then(m => m.Machines),
  },
  {
    path: 'history',
    title: 'Audit history · LinuxGuard',
    loadComponent: () =>
      import('./pages/audit-history/audit-history').then(m => m.AuditHistory),
  },
  {
    path: 'history/:id',
    title: 'Audit report · LinuxGuard',
    loadComponent: () =>
      import('./pages/audit-detail/audit-detail').then(m => m.AuditDetail),
  },
  {
    path: 'compare',
    title: 'Compare audits · LinuxGuard',
    loadComponent: () => import('./pages/compare/compare').then(m => m.Compare),
  },
  {
    path: '**',
    title: 'Not found · LinuxGuard',
    loadComponent: () => import('./pages/not-found/not-found').then(m => m.NotFound),
  },
];
