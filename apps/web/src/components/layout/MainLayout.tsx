import { Outlet, useLocation } from '@tanstack/react-router';
import { useEditorStore } from '@/stores/editorStore';
import { Footer } from './Footer';
import { Navbar } from './Navbar';

export function MainLayout() {
  const pathname = useLocation({ select: (location) => location.pathname });
  const hasDocument = useEditorStore((state) => Boolean(state.document && state.pdfFile));
  const isWorkbench = pathname === '/pdf-editor' && hasDocument;

  return (
    <div className="app-canvas flex min-h-dvh flex-col">
      {!isWorkbench && <Navbar />}
      <main className="min-w-0 flex-1">
        <Outlet />
      </main>
      {pathname === '/' && <Footer />}
    </div>
  );
}
