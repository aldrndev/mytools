import { List } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { DocumentUploadLayout } from '@/components/DocumentUploadLayout';
import { EditorToolbar } from '@/components/EditorToolbar';
import { EditsSidebar } from '@/components/EditsSidebar';
import { GlassDialog } from '@/components/layout/GlassDialog';
import { PdfUploader } from '@/components/PdfUploader';
import { PdfViewer } from '@/components/PdfViewer';
import {
  StatementBulkEditDialog,
  type StatementBulkEditSettings,
} from '@/components/StatementBulkEditDialog';
import { TutorialModal } from '@/components/TutorialModal';
import {
  createEditorStore,
  EditorStoreContext,
  type ExtractedPdfDocument,
  useEditorStore,
} from '@/stores/editorStore';

export function EditorPage() {
  const { document, pdfFile, password } = useEditorStore();
  if (!document || !pdfFile) {
    return (
      <DocumentUploadLayout
        title="Bank Statement"
        description="Buka PDF rekening koran untuk mengedit transaksi, saldo, atau teks dokumen."
      >
        <PdfUploader />
      </DocumentUploadLayout>
    );
  }

  return <EditorWorkspace key={document.id} file={pdfFile} password={password} />;
}

export function ManualPdfWorkspace({
  file,
  document,
  onClose,
}: {
  file: File;
  document: ExtractedPdfDocument;
  onClose: () => void;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const [store] = useState(() => {
    const instance = createEditorStore();
    const state = instance.getState();
    state.setPdfFile(file);
    state.setDocument(document);
    return instance;
  });
  useEffect(() => {
    const element = dialog.current;
    if (element && !element.open) element.showModal();
  }, []);
  return (
    <dialog
      ref={dialog}
      aria-label="Edit manual PDF"
      className="fixed inset-0 m-0 size-full max-h-none max-w-none overflow-hidden bg-dark-950 text-dark-100"
      onCancel={(event) => {
        event.preventDefault();
        onClose();
      }}
    >
      <EditorStoreContext.Provider value={store}>
        <EditorWorkspace file={file} password={null} onClose={onClose} />
      </EditorStoreContext.Provider>
    </dialog>
  );
}

function EditorWorkspace({
  file,
  password,
  onClose,
}: {
  file: File;
  password: string | null;
  onClose?: () => void;
}) {
  const { isLoading, error, setCurrentPage } = useEditorStore();
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [showTutorial, setShowTutorial] = useState(false);
  const [showBulkEdit, setShowBulkEdit] = useState(false);
  const [preview, setPreview] = useState<{ file: File; revision: number } | null>(null);
  const [settings, setSettings] = useState<StatementBulkEditSettings>();
  const previewFile = preview?.file ?? null;

  // Drag scrolling state
  const scrollContainerRef = useRef<HTMLDivElement>(null);
  const [isDragging, setIsDragging] = useState(false);
  const [startPos, setStartPos] = useState({ x: 0, y: 0 });
  const [scrollPos, setScrollPos] = useState({ left: 0, top: 0 });

  const handleMouseDown = (e: React.MouseEvent) => {
    // Don't trigger drag if clicking on inputs or text items
    if (
      (e.target as HTMLElement).closest('input') ||
      (e.target as HTMLElement).closest('.text-item')
    ) {
      return;
    }

    setIsDragging(true);
    setStartPos({ x: e.pageX, y: e.pageY });
    if (scrollContainerRef.current) {
      setScrollPos({
        left: scrollContainerRef.current.scrollLeft,
        top: scrollContainerRef.current.scrollTop,
      });
    }
  };

  const handleMouseMove = (e: React.MouseEvent) => {
    if (!isDragging || !scrollContainerRef.current) return;
    e.preventDefault();
    const walkX = e.pageX - startPos.x;
    const walkY = e.pageY - startPos.y;
    scrollContainerRef.current.scrollLeft = scrollPos.left - walkX;
    scrollContainerRef.current.scrollTop = scrollPos.top - walkY;
  };

  const handleMouseUp = () => {
    setIsDragging(false);
  };

  // Show editor
  return (
    <div className="flex h-dvh flex-col gap-2 overflow-hidden p-2 sm:gap-3 sm:p-4">
      {/* Header */}
      <header className="liquid-glass shrink-0 rounded-[24px] p-2 sm:px-3">
        <EditorToolbar
          onShowGuide={() => setShowTutorial(true)}
          onShowBulkEdit={onClose ? undefined : () => setShowBulkEdit(true)}
          previewFile={previewFile}
          onExitPreview={() => setPreview(null)}
          onClose={onClose}
        />
      </header>

      {/* Editor Area */}
      <div className="relative flex min-h-0 flex-1 gap-3">
        {/* PDF Viewer - Scrollable Area */}
        <section
          ref={scrollContainerRef}
          aria-label="Halaman PDF"
          className={`min-w-0 flex-1 overflow-auto rounded-[24px] border border-dark-600/60 bg-dark-950/60 p-4 pb-17 sm:p-6 lg:pb-6 ${
            isDragging ? 'cursor-grabbing select-none' : 'cursor-grab'
          }`}
          onMouseDown={handleMouseDown}
          onMouseMove={handleMouseMove}
          onMouseUp={handleMouseUp}
          onMouseLeave={handleMouseUp}
        >
          <div className="min-w-full min-h-full w-fit flex items-center justify-center mx-auto pointer-events-none">
            <div className="pointer-events-auto">
              <PdfViewer
                key={preview ? preview.revision : 'source'}
                file={previewFile ?? file}
                password={password}
                readOnly={previewFile !== null}
                fitTo={previewFile ? scrollContainerRef : undefined}
              />
            </div>
          </div>
        </section>

        {!previewFile && (
          <>
            <button
              type="button"
              onClick={() => setSidebarOpen(true)}
              className="liquid-control liquid-glass absolute right-3 bottom-3 z-20 lg:hidden"
            >
              <List className="size-5" aria-hidden="true" />
              Perubahan
            </button>

            <aside aria-label="Perubahan PDF" className="hidden w-72 shrink-0 lg:block xl:w-80">
              <EditsSidebar />
            </aside>
          </>
        )}
      </div>

      {showBulkEdit && (
        <StatementBulkEditDialog
          file={file}
          password={password}
          settings={settings}
          onPreview={(pdf, values, firstPage) => {
            if (firstPage !== undefined && (!preview || settings?.groupId !== values.groupId)) {
              setCurrentPage(firstPage - 1);
            }
            setPreview((previous) => ({ file: pdf, revision: (previous?.revision ?? 0) + 1 }));
            setSettings(values);
            setShowBulkEdit(false);
          }}
          onDismiss={() => setShowBulkEdit(false)}
        />
      )}
      <TutorialModal isOpen={showTutorial} onClose={() => setShowTutorial(false)} />
      {sidebarOpen && !previewFile && (
        <GlassDialog title="Perubahan PDF" onDismiss={() => setSidebarOpen(false)} focusHeading>
          <EditsSidebar embedded onGoToEdit={() => setSidebarOpen(false)} />
          <button
            type="button"
            onClick={() => setSidebarOpen(false)}
            className="liquid-control mt-4"
          >
            Tutup
          </button>
        </GlassDialog>
      )}

      {error && (
        <p
          role="alert"
          className="rounded-2xl border border-red-400/30 bg-dark-900 p-3 text-sm text-red-200"
        >
          {error}
        </p>
      )}

      {/* Loading Overlay */}
      {isLoading && (
        <div className="fixed inset-0 bg-dark-950/80 backdrop-blur-sm flex items-center justify-center z-50">
          <div className="glass-card p-6 sm:p-8 text-center mx-4">
            <div className="w-12 h-12 border-3 border-primary-500/30 border-t-primary-500 rounded-full animate-spin mx-auto mb-4" />
            <p role="status" className="text-lg font-medium text-dark-100">
              Memproses PDF…
            </p>
          </div>
        </div>
      )}
    </div>
  );
}
