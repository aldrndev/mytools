import type { SlipTheme, TemplateId } from '@pdf-editor/shared';
import { Link } from '@tanstack/react-router';
import { motion } from 'framer-motion';
import {
  AlertTriangle,
  ArrowLeft,
  Building2,
  Check,
  DollarSign,
  Eye,
  History,
  Palette,
  Trash2,
  User,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import { CompanyForm } from '@/components/salary-slip/CompanyForm';
import { EmployeeForm } from '@/components/salary-slip/EmployeeForm';
import { SalaryForm } from '@/components/salary-slip/SalaryForm';
import { SlipPreview } from '@/components/salary-slip/SlipPreview';
import { TemplateSelector } from '@/components/salary-slip/TemplateSelector';
import { getSalarySlip } from '@/services/api';
import { useSalarySlipStore, type WizardStep } from '@/stores/salarySlipStore';

const STEPS: { id: WizardStep; label: string; icon: React.ReactNode }[] = [
  { id: 'company', label: 'Perusahaan', icon: <Building2 className="w-4 h-4" /> },
  { id: 'employee', label: 'Karyawan', icon: <User className="w-4 h-4" /> },
  { id: 'salary', label: 'Gaji', icon: <DollarSign className="w-4 h-4" /> },
  { id: 'template', label: 'Template', icon: <Palette className="w-4 h-4" /> },
  { id: 'preview', label: 'Preview', icon: <Eye className="w-4 h-4" /> },
];

export function SalarySlipPage() {
  const [showResetModal, setShowResetModal] = useState(false);
  const {
    currentStep,
    setCurrentStep,
    nextStep,
    prevStep,
    isLoading,
    reset,
    setCompany,
    setEmployee,
    setPeriod,
    setEarnings,
    setDeductionsConfig,
    setSelectedTemplate,
    setSelectedTheme,
  } = useSalarySlipStore();

  const currentStepIndex = STEPS.findIndex((s) => s.id === currentStep);

  // Load existing salary slip if editId is provided in URL
  useEffect(() => {
    const editId = new URLSearchParams(window.location.search).get('editId');
    if (editId) {
      getSalarySlip(editId)
        .then((slip) => {
          if (slip.data) {
            setCompany(slip.data.company);
            setEmployee(slip.data.employee);
            setPeriod(slip.data.period);
            setEarnings(slip.data.earnings);
            setDeductionsConfig(slip.data.deductionsConfig);
            if (slip.templateId) setSelectedTemplate(slip.templateId as TemplateId);
            if (slip.theme) setSelectedTheme(slip.theme as SlipTheme);
          }
        })
        .catch((err) => {
          console.error('Failed to load slip for editing:', err);
        });
    }
  }, [
    setCompany,
    setEmployee,
    setPeriod,
    setEarnings,
    setDeductionsConfig,
    setSelectedTemplate,
    setSelectedTheme,
  ]);

  // Auto scroll to top when step changes
  // biome-ignore lint/correctness/useExhaustiveDependencies: Only run scroll effect on step changes
  useEffect(() => {
    window.scrollTo({ top: 0, behavior: 'auto' });
  }, [currentStep]);

  return (
    <div className="flex flex-col h-full w-full">
      {/* Premium Integrated Header */}
      <header className="sticky top-0 z-40 bg-dark-950/80 backdrop-blur-2xl border-b border-dark-800/60 shadow-sm">
        {/* Top Bar: Title & Actions */}
        <div className="max-w-5xl mx-auto px-4 sm:px-6 py-4 flex items-center justify-between">
          <div className="flex items-center gap-4">
            <Link
              to="/"
              className="flex items-center justify-center w-10 h-10 rounded-full bg-dark-800 text-dark-300 hover:text-white hover:bg-dark-700 transition-all group"
              title="Kembali ke Beranda"
            >
              <ArrowLeft className="w-5 h-5 group-hover:-translate-x-0.5 transition-transform" />
            </Link>
            <div className="h-6 w-px bg-dark-700/50 hidden sm:block"></div>
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 rounded-xl bg-linear-to-br from-emerald-500 to-emerald-600 flex items-center justify-center shadow-inner">
                <DollarSign className="w-5 h-5 text-white" />
              </div>
              <div>
                <h1 className="text-lg font-bold text-white leading-tight">Slip Gaji Generator</h1>
                <div className="flex items-center gap-2 mt-0.5">
                  <span className="relative flex h-2 w-2">
                    <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-emerald-400 opacity-75"></span>
                    <span className="relative inline-flex rounded-full h-2 w-2 bg-emerald-500"></span>
                  </span>
                  <p className="text-xs font-medium text-emerald-400/90">Draft Mode</p>
                </div>
              </div>
            </div>
          </div>

          <div className="flex items-center gap-3">
            <Link
              to="/salary-slip/history"
              className="flex items-center gap-2 px-4 py-2 rounded-xl text-sm font-semibold bg-dark-800 hover:bg-dark-700 text-emerald-400 hover:text-emerald-300 transition-all border border-dark-700/50"
            >
              <History className="w-4 h-4" />
              <span className="hidden sm:inline">Riwayat Slip</span>
            </Link>

            <button
              type="button"
              onClick={() => setShowResetModal(true)}
              className="flex items-center gap-2 px-4 py-2 rounded-xl text-sm font-semibold text-dark-300 hover:text-red-400 hover:bg-red-500/10 transition-all border border-transparent hover:border-red-500/20"
            >
              <Trash2 className="w-4 h-4" />
              <span className="hidden sm:inline">Mulai Baru</span>
            </button>
          </div>
        </div>

        {/* Bottom Bar: Progress Steps */}
        <div className="w-full">
          <div className="max-w-5xl mx-auto px-4 sm:px-6 pb-4">
            <div className="flex items-center justify-between w-full py-1">
              {STEPS.map((step, index) => {
                const isCompleted = index < currentStepIndex;
                const isCurrent = step.id === currentStep;

                let stepClass = 'text-dark-500 cursor-not-allowed opacity-60';
                if (isCurrent) {
                  stepClass = 'sm:bg-dark-800 sm:border sm:border-emerald-500/30 text-emerald-400';
                } else if (isCompleted) {
                  stepClass = 'text-dark-100 hover:text-emerald-400 cursor-pointer';
                }

                let badgeClass = 'bg-dark-800 text-dark-400';
                if (isCurrent) {
                  badgeClass =
                    'bg-emerald-500/20 text-emerald-400 ring-2 ring-emerald-500/30 ring-offset-2 ring-offset-dark-950 sm:ring-0 sm:ring-offset-0';
                } else if (isCompleted) {
                  badgeClass = 'bg-emerald-500 text-white';
                }

                return (
                  <div key={step.id} className="flex items-center flex-1 last:flex-none">
                    <button
                      type="button"
                      onClick={() => index <= currentStepIndex && setCurrentStep(step.id)}
                      disabled={index > currentStepIndex}
                      className={`flex items-center gap-3 sm:px-4 sm:py-2.5 rounded-xl transition-all duration-300 ${stepClass}`}
                      title={step.label}
                    >
                      <div
                        className={`flex items-center justify-center w-8 h-8 sm:w-7 sm:h-7 rounded-full text-sm sm:text-xs transition-colors shrink-0 ${badgeClass}`}
                      >
                        {isCompleted ? <Check className="w-4 h-4" /> : index + 1}
                      </div>
                      <span className="hidden sm:block text-sm font-semibold">{step.label}</span>
                    </button>
                    {index < STEPS.length - 1 && (
                      <div className="flex-1 h-px mx-2 sm:mx-4 bg-dark-800 relative overflow-hidden">
                        <div
                          className="absolute inset-y-0 left-0 bg-emerald-500 transition-all duration-500"
                          style={{ width: isCompleted ? '100%' : '0%' }}
                        />
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </header>

      {/* Main Content */}
      <main className="flex-1 py-8 px-4 sm:px-6 relative">
        <div className="max-w-4xl mx-auto relative z-10">
          <motion.div
            key={currentStep}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -10 }}
            transition={{ duration: 0.3 }}
          >
            {currentStep === 'company' && <CompanyForm onNext={nextStep} />}
            {currentStep === 'employee' && <EmployeeForm onNext={nextStep} onPrev={prevStep} />}
            {currentStep === 'salary' && <SalaryForm onNext={nextStep} onPrev={prevStep} />}
            {currentStep === 'template' && <TemplateSelector onNext={nextStep} onPrev={prevStep} />}
            {currentStep === 'preview' && <SlipPreview onPrev={prevStep} />}
          </motion.div>
        </div>
      </main>

      {/* Loading Overlay */}
      {isLoading && (
        <div className="fixed inset-0 bg-dark-950/80 backdrop-blur-md flex items-center justify-center z-50">
          <motion.div
            initial={{ opacity: 0, scale: 0.9 }}
            animate={{ opacity: 1, scale: 1 }}
            className="glass-card p-8 text-center border border-emerald-500/20"
          >
            <div className="w-12 h-12 border-4 border-emerald-500/20 border-t-emerald-500 rounded-full animate-spin mx-auto mb-6" />
            <h3 className="text-xl font-bold text-white mb-2">Memproses Dokumen</h3>
            <p className="text-sm text-dark-400">Harap tunggu, kalkulasi sedang berjalan...</p>
          </motion.div>
        </div>
      )}

      {/* Reset Confirmation Modal */}
      {showResetModal && (
        <div className="fixed inset-0 bg-dark-950/80 backdrop-blur-md flex items-center justify-center z-50 p-4">
          <motion.div
            initial={{ opacity: 0, scale: 0.95 }}
            animate={{ opacity: 1, scale: 1 }}
            exit={{ opacity: 0, scale: 0.95 }}
            className="glass-card p-6 md:p-8 max-w-md w-full border border-red-500/20"
          >
            <div className="flex items-center gap-4 mb-6">
              <div className="w-12 h-12 rounded-full bg-red-500/10 border border-red-500/20 flex items-center justify-center shrink-0">
                <AlertTriangle className="w-6 h-6 text-red-500" />
              </div>
              <div>
                <h3 className="text-xl font-bold text-white">Mulai Baru?</h3>
                <p className="text-dark-400 text-sm mt-1">Data sebelumnya akan dihapus</p>
              </div>
            </div>
            <p className="text-dark-300 text-sm mb-8 leading-relaxed">
              Apakah Anda yakin ingin menghapus semua data yang telah diisi? Data yang dihapus tidak
              dapat dikembalikan lagi.
            </p>
            <div className="flex items-center justify-end gap-3">
              <button
                type="button"
                onClick={() => setShowResetModal(false)}
                className="px-5 py-2.5 rounded-xl text-sm font-semibold text-dark-300 hover:text-white hover:bg-dark-800 transition-colors"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={() => {
                  reset();
                  setShowResetModal(false);
                }}
                className="px-5 py-2.5 rounded-xl text-sm font-semibold bg-red-500 hover:bg-red-600 text-white shadow-lg shadow-red-500/25 transition-all hover:scale-105"
              >
                Ya, Hapus Data
              </button>
            </div>
          </motion.div>
        </div>
      )}
    </div>
  );
}
