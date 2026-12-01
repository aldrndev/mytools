import { GlassDialog } from './layout/GlassDialog';

interface TutorialModalProps {
  isOpen: boolean;
  onClose: () => void;
}

export function TutorialModal({ isOpen, onClose }: TutorialModalProps) {
  if (!isOpen) return null;

  return (
    <GlassDialog title="Panduan editor" onDismiss={onClose}>
      <p className="mb-5 text-sm leading-relaxed text-dark-200">
        Pilih teks pada halaman untuk mengedit. Unduh PDF setelah selesai.
      </p>
      <button type="button" onClick={onClose} className="liquid-button w-full">
        Mulai edit
      </button>
    </GlassDialog>
  );
}
