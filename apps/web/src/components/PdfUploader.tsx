import { useMutation } from '@tanstack/react-query';
import { AnimatePresence, motion } from 'framer-motion';
import { AlertCircle, Lock } from 'lucide-react';
import { useCallback, useState } from 'react';
import { PdfDropzone } from '@/components/PdfDropzone';
import { ApiError, uploadPdf } from '@/services/api';
import { useEditorStore } from '@/stores/editorStore';

export function PdfUploader() {
  const { setDocument, setPdfFile, setLoading, setError, isLoading, error, setPassword } =
    useEditorStore();

  const [showPasswordPrompt, setShowPasswordPrompt] = useState(false);
  const [passwordInput, setPasswordInput] = useState('');
  const [isPasswordInvalid, setIsPasswordInvalid] = useState(false);
  const [tempFile, setTempFile] = useState<File | null>(null);

  const uploadMutation = useMutation({
    mutationFn: (vars: { file: File; password?: string }) => uploadPdf(vars.file, vars.password),
    onMutate: () => {
      setLoading(true);
      setError(null);
      setIsPasswordInvalid(false);
    },
    onSuccess: (data, { password }) => {
      if (data.success && data.document) {
        setDocument(data.document);
        setPassword(password ?? null);
      } else {
        setError(data.error || 'PDF tidak dapat dibaca.');
      }
      setLoading(false);
      setShowPasswordPrompt(false);
    },
    onError: (err, { password }) => {
      setLoading(false);
      if (err instanceof ApiError && err.code === 'PASSWORD_REQUIRED') {
        setShowPasswordPrompt(true);
        setIsPasswordInvalid(Boolean(password));
        return;
      }
      setError(err.message || 'Gagal membuka PDF.');
    },
  });

  const onDrop = useCallback(
    ([file]: File[]) => {
      if (!file) return;
      setPasswordInput('');
      setPdfFile(file);
      setTempFile(file);
      uploadMutation.mutate({ file });
    },
    [setPdfFile, uploadMutation],
  );

  const handlePasswordSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (tempFile && passwordInput) {
      uploadMutation.mutate({ file: tempFile, password: passwordInput });
    }
  };

  return (
    <motion.div
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      className="w-full max-w-2xl mx-auto"
    >
      <AnimatePresence mode="wait">
        {showPasswordPrompt ? (
          <motion.div
            key="password-prompt"
            initial={{ opacity: 0, scale: 0.9 }}
            animate={{ opacity: 1, scale: 1 }}
            exit={{ opacity: 0, scale: 0.9 }}
            className="liquid-glass rounded-[24px] p-4 sm:p-8"
          >
            <div className="flex flex-col items-center gap-6 text-center">
              <div className="w-16 h-16 rounded-full bg-yellow-500/10 flex items-center justify-center">
                <Lock className="w-8 h-8 text-yellow-500" />
              </div>
              <div>
                <h3 className="text-xl font-bold text-white">PDF terkunci</h3>
                <p className="text-dark-400 mt-2">Masukkan kata sandi untuk membuka PDF.</p>
              </div>

              <form onSubmit={handlePasswordSubmit} className="w-full max-w-sm">
                <div className="flex flex-wrap gap-2">
                  <input
                    type="password"
                    aria-label="Kata sandi PDF"
                    value={passwordInput}
                    onChange={(e) => {
                      setPasswordInput(e.target.value);
                      setIsPasswordInvalid(false);
                    }}
                    className={`min-w-0 flex-1 basis-40 bg-dark-950 border rounded-lg px-4 py-2 text-white focus:outline-none transition-colors ${
                      isPasswordInvalid
                        ? 'border-red-500 focus:border-red-500'
                        : 'border-dark-700 focus:border-primary-500'
                    }`}
                    aria-invalid={isPasswordInvalid}
                    aria-describedby={isPasswordInvalid ? 'pdf-password-error' : undefined}
                    placeholder="Kata sandi PDF"
                  />
                  <button
                    type="submit"
                    disabled={!passwordInput || isLoading}
                    className="liquid-button disabled:cursor-not-allowed"
                  >
                    {isLoading ? 'Membuka…' : 'Buka'}
                  </button>
                </div>
                {isPasswordInvalid && (
                  <p
                    id="pdf-password-error"
                    role="alert"
                    className="mt-2 text-left text-sm text-red-200"
                  >
                    Kata sandi salah. Coba lagi.
                  </p>
                )}
                <button
                  type="button"
                  onClick={() => setShowPasswordPrompt(false)}
                  className="liquid-control mt-4 text-sm"
                >
                  Batal
                </button>
              </form>
            </div>
          </motion.div>
        ) : (
          <PdfDropzone
            key="uploader"
            title="Buka rekening koran"
            description="Seret PDF rekening koran ke sini atau pilih dari perangkat."
            isLoading={isLoading}
            onDrop={onDrop}
            onDropRejected={() => setError('Pilih satu file dengan format PDF.')}
          />
        )}
      </AnimatePresence>

      {error && (
        <motion.div
          initial={{ opacity: 0, y: -10 }}
          animate={{ opacity: 1, y: 0 }}
          role="alert"
          className="mt-4 p-4 rounded-xl bg-red-500/10 border border-red-500/30 flex items-start gap-3"
        >
          <AlertCircle className="w-5 h-5 text-red-400 shrink-0 mt-0.5" />
          <div>
            <p className="text-sm text-red-300">{error}</p>
          </div>
        </motion.div>
      )}
    </motion.div>
  );
}
