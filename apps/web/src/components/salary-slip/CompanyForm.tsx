import { Building2, Upload, X } from 'lucide-react';
import { useCallback, useState } from 'react';
import { useDropzone } from 'react-dropzone';
import { useSalarySlipStore } from '@/stores/salarySlipStore';

interface CompanyFormProps {
  onNext: () => void;
}

export function CompanyForm({ onNext }: CompanyFormProps) {
  const { company, setCompany } = useSalarySlipStore();
  const [logoPreview, setLogoPreview] = useState<string | null>(company.logoBase64 || null);
  const [uploadError, setUploadError] = useState<string | null>(null);

  const onDrop = useCallback(
    (acceptedFiles: File[]) => {
      setUploadError(null);
      const file = acceptedFiles[0];
      if (file) {
        const reader = new FileReader();
        reader.onloadend = () => {
          const base64 = reader.result as string;
          setLogoPreview(base64);
          setCompany({ logoBase64: base64 });
        };
        reader.readAsDataURL(file);
      }
    },
    [setCompany],
  );

  // biome-ignore lint/suspicious/noExplicitAny: error types are unknown
  const onDropRejected = useCallback((fileRejections: any[]) => {
    const error = fileRejections[0]?.errors[0];
    if (error?.code === 'file-too-large') {
      setUploadError('Ukuran logo maksimal 2MB');
    } else {
      setUploadError('Format file tidak didukung');
    }
  }, []);

  const { getRootProps, getInputProps, isDragActive } = useDropzone({
    onDrop,
    onDropRejected,
    accept: { 'image/*': ['.png', '.jpg', '.jpeg', '.svg'] },
    maxFiles: 1,
    multiple: false,
    maxSize: 2097152, // 2MB
  });

  const removeLogo = () => {
    setLogoPreview(null);
    setCompany({ logoBase64: '' });
  };

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!company.name.trim()) {
      return;
    }
    onNext();
  };

  return (
    <div className="glass-card p-6 sm:p-8">
      <div className="flex items-center gap-4 mb-6 sm:mb-8">
        <div className="w-12 h-12 rounded-xl bg-emerald-500/20 flex items-center justify-center">
          <Building2 className="w-6 h-6 text-emerald-400" />
        </div>
        <div>
          <h2 className="text-2xl font-bold text-white">Informasi Perusahaan</h2>
          <p className="text-dark-400">Masukkan detail perusahaan untuk slip gaji</p>
        </div>
      </div>

      <form onSubmit={handleSubmit} className="space-y-6">
        {/* Logo Upload */}
        <div>
          <span className="block text-sm font-medium text-dark-300 mb-2 tracking-wide">
            Logo Perusahaan{' '}
            <span className="text-amber-400 text-xs">(Opsional tapi disarankan)</span>
          </span>
          {logoPreview ? (
            <div className="relative inline-block">
              {/* biome-ignore lint/performance/noImgElement: Vite SPA project (next/image is unavailable) */}
              <img
                src={logoPreview}
                alt="Logo preview"
                className="h-20 object-contain rounded-lg bg-white p-2"
              />
              <button
                type="button"
                aria-label="Hapus logo"
                onClick={removeLogo}
                className="absolute -top-2 -right-2 w-6 h-6 bg-red-500 rounded-full flex items-center justify-center text-white hover:bg-red-600 transition"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          ) : (
            <div
              {...getRootProps()}
              className={`upload-zone rounded-2xl p-8 text-center cursor-pointer bg-dark-900/20 border-2 border-dashed border-dark-700/50 hover:border-emerald-500/50 hover:bg-dark-800/50 transition-all ${
                isDragActive ? 'active' : ''
              }`}
            >
              <input
                id="company-logo-input"
                aria-label="Upload Logo Perusahaan"
                {...getInputProps()}
              />
              <Upload className="w-8 h-8 mx-auto mb-2 text-dark-400" />
              <p className="text-dark-300 text-sm">Drag & drop logo atau klik untuk upload</p>
              <p className="text-dark-500 text-xs mt-1">PNG, JPG, SVG (Maks. 2MB)</p>
            </div>
          )}
          {uploadError && (
            <p className="text-red-400 text-sm mt-2 font-medium bg-red-500/10 p-2 rounded-lg border border-red-500/20">
              ⚠️ {uploadError}
            </p>
          )}
        </div>

        {/* Company Name */}
        <div>
          <label
            htmlFor="company-name"
            className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
          >
            Nama Perusahaan <span className="text-red-400">*</span>
          </label>
          <input
            id="company-name"
            type="text"
            value={company.name}
            onChange={(e) => setCompany({ name: e.target.value })}
            placeholder="PT Contoh Indonesia"
            className="input-premium"
            required
          />
        </div>

        {/* Address */}
        <div>
          <label
            htmlFor="company-address"
            className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
          >
            Alamat <span className="text-amber-400 text-xs">(Opsional tapi disarankan)</span>
          </label>
          <textarea
            id="company-address"
            value={company.address || ''}
            onChange={(e) => setCompany({ address: e.target.value })}
            placeholder="Jl. Contoh No. 123, Jakarta Selatan 12345"
            rows={2}
            className="input-premium resize-none"
          />
        </div>

        {/* Submit */}
        <div className="flex justify-end pt-4">
          <button
            type="submit"
            className="bg-emerald-600 hover:bg-emerald-500 transition-colors px-8 py-3 rounded-xl font-semibold text-white"
          >
            Lanjutkan
          </button>
        </div>
      </form>
    </div>
  );
}
