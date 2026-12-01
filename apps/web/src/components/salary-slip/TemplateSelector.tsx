import type { TemplateId } from '@pdf-editor/shared';
import { ArrowLeft, Palette } from 'lucide-react';
import { useSalarySlipStore } from '@/stores/salarySlipStore';

interface TemplateSelectorProps {
  onNext: () => void;
  onPrev: () => void;
}

const TEMPLATES: { id: TemplateId; name: string; desc: string }[] = [
  { id: 'formal_standar', name: 'Standar Umum', desc: 'Susunan dua kolom' },
  { id: 'formal_compact', name: 'Slip Rahasia', desc: 'Susunan ringkas satu kolom' },
  { id: 'formal_corporate', name: 'Korporat', desc: 'Susunan formal dengan rincian penggajian' },
];

export function TemplateSelector({ onNext, onPrev }: TemplateSelectorProps) {
  const { selectedTemplate, setSelectedTemplate, orientation, setOrientation } =
    useSalarySlipStore();

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    onNext();
  };

  return (
    <div className="glass-card p-4 sm:p-8">
      <div className="flex items-center gap-4 mb-6 sm:mb-8">
        <div className="tool-icon">
          <Palette className="size-6" aria-hidden="true" />
        </div>
        <div>
          <h2 className="text-2xl font-bold text-white">Pilih templat</h2>
        </div>
      </div>

      <form onSubmit={handleSubmit} className="space-y-8">
        {/* Template Selection */}
        <div>
          <h3 className="text-lg font-semibold text-white mb-4">Tata letak</h3>
          <div className="grid gap-2 sm:grid-cols-3">
            {TEMPLATES.map((t) => (
              <button
                key={t.id}
                type="button"
                onClick={() => setSelectedTemplate(t.id)}
                aria-pressed={selectedTemplate === t.id}
                className={`rounded-2xl p-3 border-2 transition-all text-left ${
                  selectedTemplate === t.id
                    ? 'border-emerald-500 bg-emerald-500/10'
                    : 'border-dark-700/50 bg-dark-900/40 hover:border-dark-500'
                }`}
              >
                <span
                  className={`text-sm font-semibold block ${
                    selectedTemplate === t.id ? 'text-emerald-400' : 'text-white'
                  }`}
                >
                  {t.name}
                </span>
                <span className="text-xs text-dark-300">{t.desc}</span>
              </button>
            ))}
          </div>
        </div>

        {/* Orientation Selection */}
        <div>
          <h3 className="text-lg font-semibold text-white mb-4">Orientasi Kertas</h3>
          <div className="grid grid-cols-2 gap-4 max-w-sm">
            <button
              type="button"
              onClick={() => setOrientation('portrait')}
              aria-pressed={orientation === 'portrait'}
              className={`p-4 rounded-xl border-2 transition-all flex flex-col items-center gap-3 ${
                orientation === 'portrait'
                  ? 'border-emerald-500 bg-emerald-500/10'
                  : 'border-dark-700/50 bg-dark-900/40 hover:border-dark-500'
              }`}
            >
              <div className="w-10 h-14 border-2 border-current rounded flex items-center justify-center opacity-50">
                <span className="text-xs">A4</span>
              </div>
              <span
                className={`font-medium ${
                  orientation === 'portrait' ? 'text-emerald-400' : 'text-dark-300'
                }`}
              >
                Tegak
              </span>
            </button>
            <button
              type="button"
              onClick={() => setOrientation('landscape')}
              aria-pressed={orientation === 'landscape'}
              className={`p-4 rounded-xl border-2 transition-all flex flex-col items-center gap-3 ${
                orientation === 'landscape'
                  ? 'border-emerald-500 bg-emerald-500/10'
                  : 'border-dark-700/50 bg-dark-900/40 hover:border-dark-500'
              }`}
            >
              <div className="w-14 h-10 border-2 border-current rounded flex items-center justify-center opacity-50">
                <span className="text-xs">A4</span>
              </div>
              <span
                className={`font-medium ${
                  orientation === 'landscape' ? 'text-emerald-400' : 'text-dark-300'
                }`}
              >
                Mendatar
              </span>
            </button>
          </div>
        </div>

        {/* Navigation */}
        <div className="flex flex-col-reverse sm:flex-row justify-between pt-4 border-t border-dark-700 gap-4 sm:gap-0 mt-8">
          <button
            type="button"
            onClick={onPrev}
            className="flex items-center justify-center gap-2 px-6 py-3 rounded-xl font-medium text-dark-300 hover:text-white hover:bg-dark-700 transition w-full sm:w-auto"
          >
            <ArrowLeft className="w-5 h-5" />
            Kembali
          </button>
          <button type="submit" className="liquid-button px-8 w-full sm:w-auto">
            Lihat pratinjau
          </button>
        </div>
      </form>
    </div>
  );
}
