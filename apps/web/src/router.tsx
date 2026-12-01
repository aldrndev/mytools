import {
  createRootRoute,
  createRoute,
  createRouter,
  lazyRouteComponent,
} from '@tanstack/react-router';
import { MainLayout } from './components/layout/MainLayout';
import { LandingPage } from './pages/LandingPage';

const rootRoute = createRootRoute({
  component: MainLayout,
});

const indexRoute = createRoute({
  getParentRoute: () => rootRoute,
  path: '/',
  component: LandingPage,
});

const editorRoute = createRoute({
  getParentRoute: () => rootRoute,
  path: '/pdf-editor',
  component: lazyRouteComponent(() => import('./pages/EditorPage'), 'EditorPage'),
});

const salaryRoute = createRoute({
  getParentRoute: () => rootRoute,
  path: '/salary-slip',
  component: lazyRouteComponent(() => import('./pages/SalarySlipPage'), 'SalarySlipPage'),
});

const salaryHistoryRoute = createRoute({
  getParentRoute: () => rootRoute,
  path: '/salary-slip/history',
  component: lazyRouteComponent(
    () => import('./pages/SalarySlipHistoryPage'),
    'SalarySlipHistoryPage',
  ),
});

const sptRoute = createRoute({
  getParentRoute: () => rootRoute,
  path: '/spt-tahunan',
  component: lazyRouteComponent(() => import('./pages/TaxPage'), 'SptPage'),
});

const a1Route = createRoute({
  getParentRoute: () => rootRoute,
  path: '/bukti-potong-a1',
  component: lazyRouteComponent(() => import('./pages/TaxPage'), 'A1Page'),
});

const routeTree = rootRoute.addChildren([
  indexRoute,
  editorRoute,
  salaryRoute,
  salaryHistoryRoute,
  sptRoute,
  a1Route,
]);

export const router = createRouter({ routeTree, scrollRestoration: true });

declare module '@tanstack/react-router' {
  interface Register {
    router: typeof router;
  }
}
