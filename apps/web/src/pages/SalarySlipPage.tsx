import type { SlipTheme, TemplateId } from '@pdf-editor/shared';
import { motion } from 'framer-motion';
import { Check, RotateCcw } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { GlassDialog } from '@/components/layout/GlassDialog';
import { CompanyForm } from '@/components/salary-slip/CompanyForm';
import { EmployeeForm } from '@/components/salary-slip/EmployeeForm';
import { SalaryForm } from '@/components/salary-slip/SalaryForm';
import { SlipPreview } from '@/components/salary-slip/SlipPreview';
import { TemplateSelector } from '@/components/salary-slip/TemplateSelector';
import { getSalarySlip } from '@/services/api';
import { useSalarySlipStore, type WizardStep } from '@/stores/salarySlipStore';

const STEPS: { id: WizardStep; label: string }[] = [
  { id: 'company', label: 'Perusahaan' },
  { id: 'employee', label: 'Karyawan' },
  { id: 'salary', label: 'Gaji' },
  { id: 'template', label: 'Template' },
  { id: 'preview', label: 'Pratinjau' },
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
  const previousStep = useRef(currentStep);
  const stepContent = useRef<HTMLDivElement>(null);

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

  useEffect(() => {
    if (previousStep.current === currentStep) return;
    previousStep.current = currentStep;
    window.scrollTo({ top: 0, behavior: 'auto' });
    const heading = stepContent.current?.querySelector('h2');
    if (heading) {
      heading.tabIndex = -1;
      heading.focus({ preventScroll: true });
    }
  }, [currentStep]);

  return (
    <section className="workspace-frame max-w-[60rem] py-8 sm:py-12" data-accent="mint">
      <header className="tool-heading flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1>Buat slip gaji</h1>
          <p className="mt-3 text-dark-200">
            Isi data penggajian, lalu periksa slip sebelum menyimpannya.
          </p>
        </div>
        <button
          type="button"
          onClick={() => setShowResetModal(true)}
          className="liquid-control text-sm"
        >
          <RotateCcw className="size-4" aria-hidden="true" />
          Mulai baru
        </button>
      </header>

      <div className="liquid-glass mb-4 rounded-[24px] p-2 sm:mb-5">
        <ol aria-label="Langkah pembuatan slip gaji" className="grid grid-cols-5 gap-1 sm:gap-2">
          {STEPS.map((step, index) => (
            <li key={step.id} className="min-w-0">
              <button
                type="button"
                onClick={() => setCurrentStep(step.id)}
                disabled={index > currentStepIndex}
                className="wizard-step"
                aria-label={`${index + 1}. ${step.label}`}
                aria-current={index === currentStepIndex ? 'step' : undefined}
              >
                <span className="wizard-step__number" aria-hidden="true">
                  {index < currentStepIndex ? <Check className="size-4" /> : index + 1}
                </span>
                <span className="hidden sm:inline">{step.label}</span>
              </button>
            </li>
          ))}
        </ol>
        <p className="mt-1 px-3 pb-1 text-sm font-semibold text-emerald-200 sm:hidden">
          {STEPS[currentStepIndex]?.label}
        </p>
      </div>

      {/* Main Content */}
      <div ref={stepContent} className="min-w-0">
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
          </motion.div>
        </div>
      )}

      {showResetModal && (
        <GlassDialog title="Mulai slip baru?" onDismiss={() => setShowResetModal(false)}>
          <p className="mb-6 text-sm leading-relaxed text-dark-200">
            Isian formulir saat ini akan dikosongkan. Slip yang tersimpan tetap tersedia di riwayat.
          </p>
          <div className="flex flex-wrap justify-end gap-2">
            <button
              type="button"
              onClick={() => setShowResetModal(false)}
              className="liquid-control text-sm"
            >
              Batal
            </button>
            <button
              type="button"
              onClick={() => {
                reset();
                setShowResetModal(false);
              }}
              className="liquid-control bg-red-500/15 text-sm text-red-200"
            >
              Kosongkan formulir
            </button>
          </div>
        </GlassDialog>
      )}
    </section>
  );
}
