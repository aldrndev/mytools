import {
  calculateSalarySlip,
  formatRupiah,
  generateSalarySlipHTML,
  INDONESIAN_MONTH_NAMES,
  type TemplateId,
} from '@pdf-editor/shared';
import { ArrowLeft, CheckCircle2, Eye, Printer, Save } from 'lucide-react';
import { useMemo, useState } from 'react';
import { saveSalarySlip, updateSalarySlip } from '@/services/api';
import { useSalarySlipStore } from '@/stores/salarySlipStore';

interface SlipPreviewProps {
  onPrev: () => void;
}

export function SlipPreview({ onPrev }: SlipPreviewProps) {
  const {
    company,
    employee,
    period,
    earnings,
    deductionsConfig,
    selectedTemplate,
    orientation,
    isLoading,
    setLoading,
    setError,
  } = useSalarySlipStore();

  const [savedRecordId, setSavedRecordId] = useState<string | null>(() => {
    return new URLSearchParams(window.location.search).get('editId');
  });
  const [saveSuccessMessage, setSaveSuccessMessage] = useState<string | null>(null);

  const safeTemplateId: TemplateId = (selectedTemplate as string).startsWith('indonesian')
    ? 'formal_standar'
    : selectedTemplate;

  const slipCalculation = useMemo(
    () => calculateSalarySlip(company, employee, period, earnings, deductionsConfig),
    [company, employee, period, earnings, deductionsConfig],
  );

  const { previewHtml, printHtml } = useMemo(() => {
    const rawPreview = generateSalarySlipHTML(
      slipCalculation,
      safeTemplateId,
      'default',
      orientation,
      true,
    );
    const rawPrint = generateSalarySlipHTML(
      slipCalculation,
      safeTemplateId,
      'default',
      orientation,
      false,
    );

    const baseWidth = orientation === 'landscape' ? 1123 : 794;
    const responsiveStyle = `
      <style>
        @media screen {
          html {
            background: #f3f4f6;
            padding: 20px 0;
            width: 100%;
            height: 100%;
            display: flex;
            justify-content: center;
          }
          body {
            transform-origin: top center;
            transform: scale(min(1, calc((100vw - 40px) / ${baseWidth})));
            width: ${baseWidth}px;
            margin: 0 auto !important;
            background: white;
            box-shadow: 0 4px 6px -1px rgba(0, 0, 0, 0.1);
            height: auto !important;
            min-height: 100vh;
          }
        }
      </style>
    `;

    return {
      previewHtml: rawPreview.replace('</head>', `${responsiveStyle}</head>`),
      printHtml: rawPrint,
    };
  }, [slipCalculation, safeTemplateId, orientation]);

  const persistCurrentSlip = async (): Promise<string> => {
    const payloadData = {
      company,
      employee,
      period,
      earnings,
      deductionsConfig,
      grossSalary: slipCalculation.grossSalary,
      netSalary: slipCalculation.netSalary,
      calculatedDeductions: slipCalculation.deductions,
      generatedAt: slipCalculation.generatedAt,
    };

    if (savedRecordId) {
      const updated = await updateSalarySlip(savedRecordId, {
        data: payloadData,
        templateId: safeTemplateId,
        theme: 'default',
      });
      setSaveSuccessMessage('Perubahan slip gaji tersimpan di riwayat lokal.');
      return updated.id;
    }

    const created = await saveSalarySlip({
      data: payloadData,
      templateId: safeTemplateId,
      theme: 'default',
    });
    setSavedRecordId(created.id);
    setSaveSuccessMessage('Slip gaji berhasil disimpan ke riwayat lokal.');
    return created.id;
  };

  const handleSaveToHistory = async () => {
    setLoading(true);
    setError(null);
    try {
      await persistCurrentSlip();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Gagal menyimpan slip gaji');
    } finally {
      setLoading(false);
    }
  };

  const handlePrint = async () => {
    setError(null);
    try {
      await persistCurrentSlip();
    } catch {
      // Allow printing even if IndexedDB storage is restricted in private browsing
    }

    const blob = new Blob([printHtml], { type: 'text/html;charset=utf-8' });
    const blobUrl = URL.createObjectURL(blob);
    const printWindow = window.open(blobUrl, '_blank');
    if (printWindow) {
      printWindow.focus();
      setTimeout(() => URL.revokeObjectURL(blobUrl), 60_000);
    }
  };

  const deductions = slipCalculation.deductions;

  return (
    <div className="glass-card p-4 sm:p-8">
      <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4 sm:gap-0 mb-6 sm:mb-8">
        <div className="flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-emerald-500/20 flex items-center justify-center">
            <Eye className="w-6 h-6 text-emerald-400" />
          </div>
          <div>
            <h2 className="text-2xl font-bold text-white">Preview &amp; Download</h2>
            <p className="text-dark-400">Diproses 100% lokal di perangkat Anda tanpa server</p>
          </div>
        </div>

        {saveSuccessMessage && (
          <div className="flex items-center gap-2 px-3.5 py-2 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-300 text-xs font-medium">
            <CheckCircle2 className="w-4 h-4 shrink-0 text-emerald-400" />
            <span>{saveSuccessMessage}</span>
          </div>
        )}
      </div>

      {/* Summary Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-4 mb-6 sm:mb-8">
        <div className="bg-dark-900/40 rounded-2xl p-5 border border-dark-700/50 shadow-sm">
          <p className="text-dark-400 text-sm mb-1">Periode</p>
          <p className="text-white font-semibold">
            {INDONESIAN_MONTH_NAMES[period.month - 1]} {period.year}
          </p>
        </div>
        <div className="bg-dark-900/40 rounded-2xl p-5 border border-dark-700/50 shadow-sm">
          <p className="text-dark-400 text-sm mb-1">Gaji Kotor</p>
          <p className="text-emerald-400 font-semibold">
            {formatRupiah(slipCalculation.grossSalary)}
          </p>
        </div>
        <div className="bg-emerald-500/20 rounded-xl p-4 border border-emerald-500/50">
          <p className="text-emerald-300 text-sm mb-1">Take Home Pay</p>
          <p className="text-emerald-400 font-bold text-xl">
            {formatRupiah(slipCalculation.netSalary)}
          </p>
        </div>
      </div>

      {/* Deductions Breakdown */}
      <div className="bg-dark-900/20 rounded-2xl p-5 mb-6 sm:mb-8 border border-dark-700/50 shadow-sm">
        <h4 className="font-medium text-white mb-3">Rincian Potongan</h4>
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4 text-sm">
          <div>
            <p className="text-dark-400">PPh 21</p>
            <p className="text-red-400 font-medium">{formatRupiah(deductions.pph21)}</p>
          </div>
          <div>
            <p className="text-dark-400">BPJS Kesehatan</p>
            <p className="text-red-400 font-medium">
              {formatRupiah(deductions.bpjsKesehatanEmployee)}
            </p>
          </div>
          <div>
            <p className="text-dark-400">BPJS JHT</p>
            <p className="text-red-400 font-medium">{formatRupiah(deductions.bpjsJhtEmployee)}</p>
          </div>
          <div>
            <p className="text-dark-400">BPJS JP</p>
            <p className="text-red-400 font-medium">{formatRupiah(deductions.bpjsJpEmployee)}</p>
          </div>
        </div>
      </div>

      {/* Preview Frame */}
      <div
        className="bg-white rounded-xl overflow-hidden mb-6 sm:mb-8"
        style={{ minHeight: '500px' }}
      >
        <iframe
          srcDoc={previewHtml}
          className="w-full h-[500px] sm:h-[600px] border-0"
          title="Salary Slip Preview"
        />
      </div>

      {/* Navigation */}
      <div className="flex flex-col-reverse lg:flex-row justify-between pt-4 border-t border-dark-700 gap-4 lg:gap-0">
        <button
          type="button"
          onClick={onPrev}
          className="flex items-center justify-center gap-2 px-6 py-3 rounded-xl font-medium text-dark-300 hover:text-white hover:bg-dark-700 transition w-full lg:w-auto"
        >
          <ArrowLeft className="w-5 h-5" />
          Kembali
        </button>

        <div className="flex flex-col sm:flex-row gap-3">
          <button
            type="button"
            onClick={handleSaveToHistory}
            disabled={isLoading}
            className="flex items-center justify-center gap-2 px-6 py-3 rounded-xl font-medium bg-dark-700 text-white hover:bg-dark-600 transition disabled:opacity-50 w-full sm:w-auto"
          >
            <Save className="w-5 h-5" />
            {savedRecordId ? 'Perbarui Riwayat' : 'Simpan Riwayat'}
          </button>

          <button
            type="button"
            onClick={handlePrint}
            disabled={isLoading}
            className="bg-emerald-600 hover:bg-emerald-500 transition-colors flex items-center justify-center gap-2 px-8 py-3 rounded-xl font-semibold text-white disabled:opacity-50 w-full sm:w-auto"
          >
            <Printer className="w-5 h-5" />
            Cetak / Simpan PDF
          </button>
        </div>
      </div>
    </div>
  );
}
