import { useMutation } from '@tanstack/react-query';
import { Link } from '@tanstack/react-router';
import {
  ArrowLeft,
  Calculator,
  CheckCircle,
  ChevronLeft,
  ChevronRight,
  CircleHelp,
  Download,
  X,
  ZoomIn,
  ZoomOut,
} from 'lucide-react';
import { type EditRequest, editPdf } from '@/services/api';
import { useEditorStore } from '@/stores/editorStore';

function downloadPdf(url: string, filename: string) {
  const link = window.document.createElement('a');
  link.href = url;
  link.download = filename;
  window.document.body.appendChild(link);
  link.click();
  link.remove();
  if (url.startsWith('blob:')) setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

export function EditorToolbar({
  onShowGuide,
  onShowBulkEdit,
  previewFile,
  onExitPreview,
  onClose,
}: {
  onShowGuide: () => void;
  onShowBulkEdit?: () => void;
  previewFile: File | null;
  onExitPreview: () => void;
  onClose?: () => void;
}) {
  const {
    document,
    pdfFile,
    currentPage,
    zoom,
    setCurrentPage,
    setZoom,
    reset,
    getModifiedItems,
    setLoading,
    setError,
    password,
  } = useEditorStore();

  const modifiedItems = getModifiedItems();
  const hasChanges = modifiedItems.length > 0;

  const saveMutation = useMutation({
    mutationFn: async () => {
      if (!document) throw new Error('No document loaded');

      const edits: EditRequest['edits'] = modifiedItems.map((item) => {
        const textToCheck = item.originalText || item.text;
        const isNumeric =
          /^[-+]?[\d.,\s]+(?:\s*(?:CR|DB|DR))?$/i.test(textToCheck.trim()) &&
          !textToCheck.includes('/') &&
          !/[a-zA-Z]{3,}/.test(textToCheck.trim()) &&
          /\d/.test(textToCheck.trim());

        let shift = 0;
        const originalLength = item.originalText.length;
        const newLength = item.text.length;

        // Shift is only applicable to right-aligned numeric fields (e.g. monetary amounts in tables)
        if (isNumeric && originalLength > 0 && item.width > 0) {
          const avgCharWidth = item.width / originalLength;
          shift = (newLength - originalLength) * avgCharWidth;
        }

        return {
          textItemId: item.id,
          pageIndex: item.pageIndex,
          originalText: item.originalText,
          newText: item.text,
          x: item.x,
          y: item.y,
          width: item.width,
          height: item.height,
          fontSize: item.fontSize,
          fontName: item.fontName,
          shift: shift,
          isNumeric: isNumeric,
        };
      });

      return editPdf(
        {
          documentId: document.id,
          file: pdfFile,
          edits,
          password: password || undefined,
        },
        document,
      );
    },
    onMutate: () => {
      setLoading(true);
    },
    onSuccess: (data) => {
      setLoading(false);
      if (data.success && data.downloadUrl) {
        const filename = pdfFile?.name || 'document.pdf';
        downloadPdf(
          data.downloadUrl,
          filename.startsWith('edited-') ? filename : `edited-${filename}`,
        );
      } else {
        setError(data.error || 'Failed to save PDF');
      }
    },
    onError: (err: Error) => {
      setLoading(false);
      setError(err.message);
    },
  });

  if (!document) return null;

  return (
    <div className="mx-auto max-w-screen-2xl">
      <div className="flex flex-wrap items-center gap-x-3 gap-y-2">
        {/* File Info */}
        <div className="flex w-full min-w-0 items-center gap-2 lg:w-auto lg:flex-1">
          {previewFile || onClose ? (
            <button
              type="button"
              aria-label={onClose ? 'Kembali ke formulir pajak' : 'Kembali ke editor'}
              onClick={onClose ?? onExitPreview}
              className="liquid-control shrink-0 text-sm"
            >
              <ArrowLeft className="size-4" aria-hidden="true" />
              Kembali
            </button>
          ) : (
            <Link to="/" aria-label="Kembali ke beranda" className="liquid-control shrink-0 px-0">
              <ArrowLeft className="w-5 h-5" />
            </Link>
          )}
          <div className="min-w-0">
            <h1 className="break-all text-sm font-semibold text-dark-100 lg:truncate">
              {pdfFile?.name || 'Dokumen PDF'}
            </h1>
            {previewFile && <p className="text-xs text-dark-200">Pratinjau PDF</p>}
            {onClose && <p className="text-xs text-dark-200">Edit manual</p>}
          </div>
        </div>

        {/* Page Navigation */}
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => setCurrentPage(Math.max(0, currentPage - 1))}
            disabled={currentPage === 0}
            aria-label="Halaman sebelumnya"
            className="liquid-control px-0 disabled:opacity-45"
          >
            <ChevronLeft className="w-5 h-5" />
          </button>
          <span className="text-sm tabular-nums font-medium whitespace-nowrap">
            {currentPage + 1} / {document.totalPages}
          </span>
          <button
            type="button"
            onClick={() => setCurrentPage(Math.min(document.totalPages - 1, currentPage + 1))}
            disabled={currentPage === document.totalPages - 1}
            aria-label="Halaman berikutnya"
            className="liquid-control px-0 disabled:opacity-45"
          >
            <ChevronRight className="w-5 h-5" />
          </button>
        </div>

        {/* Zoom Controls */}
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => setZoom(zoom - 0.25)}
            disabled={zoom <= 0.5}
            aria-label="Perkecil"
            className="liquid-control px-0 disabled:opacity-45"
          >
            <ZoomOut className="w-5 h-5" />
          </button>
          <span className="min-w-10 text-center text-sm tabular-nums font-medium">
            {Math.round(zoom * 100)}%
          </span>
          <button
            type="button"
            onClick={() => setZoom(zoom + 0.25)}
            disabled={zoom >= 3}
            aria-label="Perbesar"
            className="liquid-control px-0 disabled:opacity-45"
          >
            <ZoomIn className="w-5 h-5" />
          </button>
        </div>

        {/* Changes Indicator */}
        {hasChanges && !previewFile && (
          <div className="flex items-center gap-2 px-3 py-1.5 rounded-full bg-green-500/10 border border-green-500/30">
            <CheckCircle className="w-4 h-4 text-green-400" />
            <span className="text-sm text-green-400 font-medium">
              {modifiedItems.length} perubahan
            </span>
          </div>
        )}

        {/* Actions */}
        <div className="flex flex-wrap items-center gap-2 sm:ml-auto">
          {onShowBulkEdit && (
            <button type="button" onClick={onShowBulkEdit} className="liquid-control text-sm">
              <Calculator className="size-4" aria-hidden="true" />
              {previewFile ? 'Ubah pengaturan' : 'Edit transaksi otomatis'}
            </button>
          )}
          {!previewFile && (
            <>
              <button
                type="button"
                aria-label="Panduan editor"
                onClick={onShowGuide}
                className="liquid-control px-0"
              >
                <CircleHelp className="size-5" aria-hidden="true" />
              </button>
              {!onClose && (
                <button
                  type="button"
                  aria-label="Tutup dokumen"
                  onClick={reset}
                  className="liquid-control"
                >
                  <X className="size-4" />
                  <span className="hidden xl:inline">Tutup</span>
                </button>
              )}
            </>
          )}

          <button
            type="button"
            onClick={() => {
              if (previewFile) downloadPdf(URL.createObjectURL(previewFile), previewFile.name);
              else saveMutation.mutate();
            }}
            disabled={(!previewFile && !hasChanges) || saveMutation.isPending}
            className="liquid-button text-sm disabled:cursor-not-allowed"
          >
            {saveMutation.isPending ? (
              <>
                <div className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />
                <span>Menyimpan…</span>
              </>
            ) : (
              <>
                <Download className="w-4 h-4" />
                <span>Unduh PDF</span>
              </>
            )}
          </button>
        </div>
      </div>
    </div>
  );
}
