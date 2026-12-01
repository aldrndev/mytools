import { motion } from 'framer-motion';
import { FileText, Upload } from 'lucide-react';
import { useDropzone } from 'react-dropzone';

export function PdfDropzone({
  isLoading,
  onDrop,
  onDropRejected,
  title,
  description,
}: {
  isLoading: boolean;
  onDrop: (files: File[]) => void;
  onDropRejected: () => void;
  title: string;
  description: string;
}) {
  const { getRootProps, getInputProps, isDragActive, open } = useDropzone({
    onDrop,
    accept: {
      'application/pdf': ['.pdf'],
    },
    maxFiles: 1,
    multiple: false,
    noClick: true,
    noKeyboard: true,
    disabled: isLoading,
    onDropRejected,
  });

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}>
      <div
        {...getRootProps()}
        className={`upload-zone rounded-[24px] bg-dark-950/30 p-6 text-center sm:p-10 ${
          isDragActive ? 'active' : ''
        } ${isLoading ? 'opacity-50 cursor-not-allowed' : ''}`}
      >
        <input {...getInputProps({ 'aria-label': 'File PDF' })} />

        <div className="flex flex-col items-center gap-4">
          {isLoading ? (
            <>
              <div className="w-16 h-16 rounded-full bg-dark-700 flex items-center justify-center animate-pulse">
                <FileText className="w-8 h-8 text-primary-400" />
              </div>
              <div>
                <p role="status" className="text-lg font-medium text-dark-200">
                  Memproses PDF…
                </p>
              </div>
            </>
          ) : (
            <>
              <motion.div
                className="w-14 h-14 rounded-full bg-linear-to-br from-primary-500/20 to-primary-600/10 flex items-center justify-center"
                animate={{ scale: isDragActive ? 1.1 : 1 }}
                transition={{ duration: 0.2 }}
              >
                <Upload className="w-7 h-7 text-primary-400" />
              </motion.div>

              <div>
                <p className="text-lg font-semibold text-dark-100">
                  {isDragActive ? 'Lepas file PDF di sini' : title}
                </p>
                <p className="mt-1 text-sm text-dark-300">{description}</p>
              </div>
              <button type="button" onClick={open} className="liquid-button">
                Pilih file PDF
              </button>
            </>
          )}
        </div>
      </div>
    </motion.div>
  );
}
