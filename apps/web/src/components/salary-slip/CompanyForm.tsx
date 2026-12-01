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
    <div className="glass-card p-4 sm:p-8">
      <div className="flex items-center gap-4 mb-6 sm:mb-8">
        <div className="tool-icon">
          <Building2 className="size-6" aria-hidden="true" />
        </div>
        <div>
          <h2 className="text-2xl font-bold text-white">Informasi Perusahaan</h2>
        </div>
      </div>

      <form onSubmit={handleSubmit} className="space-y-6">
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
            Alamat <span className="text-dark-400 text-xs">(opsional)</span>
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

        {/* Logo Upload */}
        <div>
          <span className="block text-sm font-medium text-dark-300 mb-2 tracking-wide">
            Logo perusahaan <span className="text-dark-400 text-xs">(opsional)</span>
          </span>
          {logoPreview ? (
            <div className="relative inline-block">
              {/* biome-ignore lint/performance/noImgElement: Vite SPA project (next/image is unavailable) */}
              <img
                src={logoPreview}
                alt="Pratinjau logo perusahaan"
                className="h-20 object-contain rounded-lg bg-white p-2"
              />
              <button
                type="button"
                aria-label="Hapus logo"
                onClick={removeLogo}
                className="liquid-control absolute -top-2 -right-2 bg-dark-900 text-red-200"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          ) : (
            <div
              {...getRootProps({ role: 'button', 'aria-label': 'Pilih logo perusahaan' })}
              className={`upload-zone flex min-h-14 cursor-pointer items-center gap-3 rounded-2xl bg-dark-950/25 px-4 py-3 ${
                isDragActive ? 'active' : ''
              }`}
            >
              <input
                id="company-logo-input"
                aria-label="Upload Logo Perusahaan"
                {...getInputProps()}
              />
              <Upload className="size-5 shrink-0 text-emerald-200" aria-hidden="true" />
              <div>
                <p className="text-sm font-semibold">Pilih atau seret logo</p>
                <p className="mt-0.5 text-xs text-dark-300">PNG, JPG, atau SVG · maks. 2 MB</p>
              </div>
            </div>
          )}
          {uploadError && (
            <p
              role="alert"
              className="text-red-300 text-sm mt-2 font-medium bg-red-500/10 p-2 rounded-lg border border-red-500/20"
            >
              {uploadError}
            </p>
          )}
        </div>

        {/* Submit */}
        <div className="flex justify-end pt-4">
          <button type="submit" className="liquid-button px-8">
            Lanjutkan
          </button>
        </div>
      </form>
    </div>
  );
}
