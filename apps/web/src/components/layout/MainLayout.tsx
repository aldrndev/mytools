import { Outlet, useLocation } from '@tanstack/react-router';
import { Footer } from './Footer';
import { Navbar } from './Navbar';

export function MainLayout() {
  const location = useLocation();
  const isToolPage =
    location.pathname.includes('pdf-editor') || location.pathname.includes('salary-slip');

  return (
    <div className="min-h-screen flex flex-col bg-dark-950">
      {!isToolPage && <Navbar />}
      <main className={`flex-1 ${isToolPage ? '' : 'pt-24 pb-8'}`}>
        <Outlet />
      </main>
      {!isToolPage && <Footer />}
    </div>
  );
}
