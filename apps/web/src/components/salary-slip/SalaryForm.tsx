import {
  calculateAllDeductions,
  calculateGrossSalary,
  calculateNetSalary,
  formatRupiah,
} from '@pdf-editor/shared';
import { ArrowLeft, DollarSign, Info, Plus, Trash2 } from 'lucide-react';
import { useEffect } from 'react';
import { useSalarySlipStore } from '@/stores/salarySlipStore';

interface SalaryFormProps {
  onNext: () => void;
  onPrev: () => void;
}

export function SalaryForm({ onNext, onPrev }: SalaryFormProps) {
  const {
    earnings,
    setEarnings,
    deductionsConfig,
    setDeductionsConfig,
    employee,
    setCalculatedValues,
  } = useSalarySlipStore();

  // JKK Risk Level is now hidden and defaults to LOW internally.

  // Calculate deductions whenever earnings or config changes
  useEffect(() => {
    const gross = calculateGrossSalary(earnings);
    const deductions = calculateAllDeductions(earnings, deductionsConfig, employee.ptkpStatus);
    const net = calculateNetSalary(gross, deductions);
    setCalculatedValues(gross, net, deductions);
  }, [earnings, deductionsConfig, employee.ptkpStatus, setCalculatedValues]);

  const grossSalary = calculateGrossSalary(earnings);
  const deductions = calculateAllDeductions(earnings, deductionsConfig, employee.ptkpStatus);
  const netSalary = calculateNetSalary(grossSalary, deductions);

  const handleAddCustomDeduction = () => {
    setDeductionsConfig({
      customDeductions: [...deductionsConfig.customDeductions, { name: '', amount: 0 }],
    });
  };

  const handleRemoveCustomDeduction = (index: number) => {
    setDeductionsConfig({
      customDeductions: deductionsConfig.customDeductions.filter(
        (_: { name: string; amount: number }, i: number) => i !== index,
      ),
    });
  };

  const handleUpdateCustomDeduction = (
    index: number,
    field: 'name' | 'amount',
    value: string | number,
  ) => {
    const updated = deductionsConfig.customDeductions.map(
      (d: { name: string; amount: number }, i: number) =>
        i === index ? { ...d, [field]: value } : d,
    );
    setDeductionsConfig({ customDeductions: updated });
  };

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (earnings.basicSalary <= 0) {
      return;
    }
    onNext();
  };

  const formatInput = (value: number) => (value === 0 ? '' : value.toString());

  return (
    <div className="glass-card p-6 sm:p-8">
      <div className="flex items-center gap-4 mb-6 sm:mb-8">
        <div className="w-12 h-12 rounded-xl bg-emerald-500/20 flex items-center justify-center">
          <DollarSign className="w-6 h-6 text-emerald-400" />
        </div>
        <div>
          <h2 className="text-2xl font-bold text-white">Komponen Gaji</h2>
          <p className="text-dark-400">Masukkan detail pendapatan dan konfigurasi potongan</p>
        </div>
      </div>

      <form onSubmit={handleSubmit}>
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-8">
          {/* Left Column - Earnings */}
          <div className="space-y-6">
            <h3 className="text-lg font-semibold text-white border-b border-dark-700 pb-2">
              Pendapatan
            </h3>

            {/* Basic Salary */}
            <div>
              <label
                htmlFor="basic-salary"
                className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
              >
                Gaji Pokok <span className="text-red-400">*</span>
              </label>
              <div className="relative">
                <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400">Rp</span>
                <input
                  id="basic-salary"
                  type="number"
                  value={formatInput(earnings.basicSalary)}
                  onChange={(e) =>
                    setEarnings({ basicSalary: Number.parseInt(e.target.value, 10) || 0 })
                  }
                  placeholder="0"
                  className="input-premium-with-icon"
                  required
                  min="0"
                />
              </div>
            </div>

            {/* Allowances Grid */}
            <div className="grid grid-cols-2 gap-4">
              <div>
                <label
                  htmlFor="position-allowance"
                  className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
                >
                  Tunjangan Jabatan
                </label>
                <div className="relative">
                  <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400 text-sm">
                    Rp
                  </span>
                  <input
                    id="position-allowance"
                    type="number"
                    value={formatInput(earnings.positionAllowance)}
                    onChange={(e) =>
                      setEarnings({
                        positionAllowance: Number.parseInt(e.target.value, 10) || 0,
                      })
                    }
                    placeholder="0"
                    className="input-premium-sm"
                    min="0"
                  />
                </div>
              </div>
              <div>
                <label
                  htmlFor="transport-allowance"
                  className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
                >
                  Tunjangan Transport
                </label>
                <div className="relative">
                  <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400 text-sm">
                    Rp
                  </span>
                  <input
                    id="transport-allowance"
                    type="number"
                    value={formatInput(earnings.transportAllowance)}
                    onChange={(e) =>
                      setEarnings({
                        transportAllowance: Number.parseInt(e.target.value, 10) || 0,
                      })
                    }
                    placeholder="0"
                    className="input-premium-sm"
                    min="0"
                  />
                </div>
              </div>
              <div>
                <label
                  htmlFor="meal-allowance"
                  className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
                >
                  Tunjangan Makan
                </label>
                <div className="relative">
                  <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400 text-sm">
                    Rp
                  </span>
                  <input
                    id="meal-allowance"
                    type="number"
                    value={formatInput(earnings.mealAllowance)}
                    onChange={(e) =>
                      setEarnings({
                        mealAllowance: Number.parseInt(e.target.value, 10) || 0,
                      })
                    }
                    placeholder="0"
                    className="input-premium-sm"
                    min="0"
                  />
                </div>
              </div>
              <div>
                <label
                  htmlFor="overtime-allowance"
                  className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
                >
                  Lembur
                </label>
                <div className="relative">
                  <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400 text-sm">
                    Rp
                  </span>
                  <input
                    id="overtime-allowance"
                    type="number"
                    value={formatInput(earnings.overtime)}
                    onChange={(e) =>
                      setEarnings({ overtime: Number.parseInt(e.target.value, 10) || 0 })
                    }
                    placeholder="0"
                    className="input-premium-sm"
                    min="0"
                  />
                </div>
              </div>
              <div>
                <label
                  htmlFor="bonus-allowance"
                  className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
                >
                  Bonus
                </label>
                <div className="relative">
                  <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400 text-sm">
                    Rp
                  </span>
                  <input
                    id="bonus-allowance"
                    type="number"
                    value={formatInput(earnings.bonus)}
                    onChange={(e) =>
                      setEarnings({ bonus: Number.parseInt(e.target.value, 10) || 0 })
                    }
                    placeholder="0"
                    className="input-premium-sm"
                    min="0"
                  />
                </div>
              </div>
              <div>
                <label
                  htmlFor="thr-allowance"
                  className="block text-sm font-medium text-dark-300 mb-2 tracking-wide"
                >
                  THR
                </label>
                <div className="relative">
                  <span className="absolute left-4 top-1/2 -translate-y-1/2 text-dark-400 text-sm">
                    Rp
                  </span>
                  <input
                    id="thr-allowance"
                    type="number"
                    value={formatInput(earnings.thr)}
                    onChange={(e) => setEarnings({ thr: Number.parseInt(e.target.value, 10) || 0 })}
                    placeholder="0"
                    className="input-premium-sm"
                    min="0"
                  />
                </div>
              </div>
            </div>
          </div>

          {/* Right Column - Deductions Config & Summary */}
          <div className="space-y-6">
            <h3 className="text-lg font-semibold text-white border-b border-dark-700 pb-2">
              Konfigurasi Potongan
            </h3>

            {/* BPJS Toggles */}
            <div className="space-y-3">
              <label className="flex items-center gap-3 cursor-pointer">
                <input
                  type="checkbox"
                  checked={deductionsConfig.includeBpjsKesehatan}
                  onChange={(e) =>
                    setDeductionsConfig({
                      includeBpjsKesehatan: e.target.checked,
                    })
                  }
                  className="w-5 h-5 rounded bg-dark-900/50 border-dark-700 text-emerald-500 focus:ring-emerald-500 focus:ring-offset-dark-950"
                />
                <span className="text-dark-200">
                  BPJS Kesehatan (5%: 4% perusahaan, 1% karyawan)
                </span>
              </label>
              <label className="flex items-center gap-3 cursor-pointer">
                <input
                  type="checkbox"
                  checked={deductionsConfig.includeBpjsKetenagakerjaan}
                  onChange={(e) =>
                    setDeductionsConfig({
                      includeBpjsKetenagakerjaan: e.target.checked,
                    })
                  }
                  className="w-5 h-5 rounded bg-dark-900/50 border-dark-700 text-emerald-500 focus:ring-emerald-500 focus:ring-offset-dark-950"
                />
                <span className="text-dark-200">BPJS Ketenagakerjaan (JKK, JKM, JHT, JP)</span>
              </label>
            </div>

            {/* Custom Deductions */}
            <div>
              <div className="flex items-center justify-between mb-2">
                <span className="text-sm font-medium text-dark-200">Potongan Lain</span>
                <button
                  type="button"
                  onClick={handleAddCustomDeduction}
                  className="flex items-center gap-1 text-xs text-emerald-400 hover:text-emerald-300 transition"
                >
                  <Plus className="w-4 h-4" />
                  Tambah
                </button>
              </div>
              {deductionsConfig.customDeductions.map(
                (deduction: { name: string; amount: number }, index: number) => (
                  <div
                    // biome-ignore lint/suspicious/noArrayIndexKey: Dynamic form input list indexed key
                    key={`custom-deduction-${deduction.name}-${index}`}
                    className="flex gap-2 mb-2"
                  >
                    <input
                      type="text"
                      value={deduction.name}
                      onChange={(e) => handleUpdateCustomDeduction(index, 'name', e.target.value)}
                      placeholder="Nama potongan"
                      className="input-premium-sm flex-1"
                    />
                    <div className="relative w-32">
                      <span className="absolute left-3 top-1/2 -translate-y-1/2 text-dark-400 text-xs">
                        Rp
                      </span>
                      <input
                        type="number"
                        value={deduction.amount || ''}
                        onChange={(e) =>
                          handleUpdateCustomDeduction(
                            index,
                            'amount',
                            Number.parseInt(e.target.value, 10) || 0,
                          )
                        }
                        placeholder="0"
                        className="input-premium-sm pl-8"
                      />
                    </div>
                    <button
                      type="button"
                      onClick={() => handleRemoveCustomDeduction(index)}
                      className="p-2 text-red-400 hover:text-red-300 hover:bg-red-500/10 rounded-lg transition"
                    >
                      <Trash2 className="w-4 h-4" />
                    </button>
                  </div>
                ),
              )}
            </div>

            {/* Calculation Summary */}
            <div className="bg-dark-900/40 rounded-2xl p-5 space-y-4 border border-dark-700/50 shadow-sm">
              <h4 className="font-medium text-white flex items-center gap-2">
                <Info className="w-4 h-4 text-emerald-400" />
                Ringkasan Perhitungan
              </h4>
              <div className="space-y-2 text-sm">
                <div className="flex justify-between text-dark-300">
                  <span>Total Pendapatan (Gross)</span>
                  <span className="text-emerald-400 font-medium">{formatRupiah(grossSalary)}</span>
                </div>
                <div className="flex justify-between text-dark-300">
                  <span>PPh 21</span>
                  <span className="text-red-400">-{formatRupiah(deductions.pph21)}</span>
                </div>
                {deductionsConfig.includeBpjsKesehatan && (
                  <div className="flex justify-between text-dark-300">
                    <span>BPJS Kesehatan</span>
                    <span className="text-red-400">
                      -{formatRupiah(deductions.bpjsKesehatanEmployee)}
                    </span>
                  </div>
                )}
                {deductionsConfig.includeBpjsKetenagakerjaan && (
                  <>
                    <div className="flex justify-between text-dark-300">
                      <span>BPJS JHT</span>
                      <span className="text-red-400">
                        -{formatRupiah(deductions.bpjsJhtEmployee)}
                      </span>
                    </div>
                    <div className="flex justify-between text-dark-300">
                      <span>BPJS JP</span>
                      <span className="text-red-400">
                        -{formatRupiah(deductions.bpjsJpEmployee)}
                      </span>
                    </div>
                  </>
                )}
                {deductionsConfig.customDeductions.map(
                  (d: { name: string; amount: number }, i: number) => (
                    <div
                      // biome-ignore lint/suspicious/noArrayIndexKey: Summary list indexed key
                      key={`summary-deduction-${d.name}-${i}`}
                      className="flex justify-between text-dark-300"
                    >
                      <span>{d.name || 'Potongan lain'}</span>
                      <span className="text-red-400">-{formatRupiah(d.amount)}</span>
                    </div>
                  ),
                )}
                <div className="border-t border-dark-600 pt-2 flex justify-between font-semibold">
                  <span className="text-white">Take Home Pay</span>
                  <span className="text-emerald-400 text-lg">{formatRupiah(netSalary)}</span>
                </div>
              </div>
            </div>
          </div>
        </div>

        {/* Navigation */}
        <div className="flex justify-between pt-8 border-t border-dark-700 mt-8">
          <button
            type="button"
            onClick={onPrev}
            className="flex items-center gap-2 px-6 py-3 rounded-xl font-medium text-dark-300 hover:text-white hover:bg-dark-700 transition"
          >
            <ArrowLeft className="w-5 h-5" />
            Kembali
          </button>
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
