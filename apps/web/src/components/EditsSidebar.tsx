import { Edit3, Undo2 } from 'lucide-react';
import { useEditorStore } from '@/stores/editorStore';

export function EditsSidebar({
  embedded = false,
  onGoToEdit,
}: {
  embedded?: boolean;
  onGoToEdit?: () => void;
}) {
  const { document, updateTextItem, setCurrentPage, setEditingItemId } = useEditorStore();
  const modifiedItems =
    document?.pages.flatMap((page) => page.textItems.filter((item) => item.isModified)) ?? [];

  return (
    <div className={embedded ? '' : 'glass-card flex h-full flex-col overflow-hidden p-5'}>
      {!embedded && (
        <div className="mb-4 flex shrink-0 items-center gap-2 text-dark-100">
          <Edit3 className="size-5 text-primary-300" aria-hidden="true" />
          <h2 className="flex-1 font-semibold">Perubahan PDF</h2>
          <span className="tabular-nums text-sm text-dark-300">{modifiedItems.length}</span>
        </div>
      )}
      {modifiedItems.length === 0 ? (
        <div className="rounded-2xl border border-dark-600/50 bg-dark-950/25 p-4">
          <p className="text-sm font-medium">Belum ada perubahan</p>
          <p className="mt-1 text-sm leading-relaxed text-dark-300">
            Pilih teks pada halaman PDF untuk mengeditnya.
          </p>
        </div>
      ) : (
        <ul className="min-h-0 flex-1 space-y-2 overflow-y-auto">
          {modifiedItems.map((item) => (
            <li key={item.id} className="rounded-2xl border border-dark-600/60 bg-dark-950/35 p-3">
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs text-dark-300">Halaman {item.pageIndex + 1}</span>
                <button
                  type="button"
                  onClick={() => updateTextItem(item.id, item.originalText)}
                  className="liquid-control px-0"
                  aria-label={`Batalkan perubahan: ${item.text}`}
                >
                  <Undo2 className="size-4" aria-hidden="true" />
                </button>
              </div>
              <dl className="space-y-1 break-words text-sm">
                <div>
                  <dt className="text-xs text-dark-400">Semula</dt>
                  <dd className="text-red-200 line-through">{item.originalText}</dd>
                </div>
                <div>
                  <dt className="text-xs text-dark-400">Sekarang</dt>
                  <dd className="text-emerald-200">{item.text}</dd>
                </div>
              </dl>
              <button
                type="button"
                onClick={() => {
                  setCurrentPage(item.pageIndex);
                  setEditingItemId(item.id);
                  onGoToEdit?.();
                }}
                className="mt-2 min-h-11 rounded-lg text-sm font-semibold text-primary-300"
              >
                Kembali ke teks
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
