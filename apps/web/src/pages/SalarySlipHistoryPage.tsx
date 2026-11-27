import type { SavedSalarySlip } from '@pdf-editor/shared';
import { formatRupiah } from '@pdf-editor/shared';
import { Link, useNavigate } from '@tanstack/react-router';
import {
  ArrowLeft,
  Calendar,
  DollarSign,
  Download,
  Edit,
  Eye,
  FileText,
  Plus,
  RefreshCw,
  Search,
  Trash2,
  Upload,
  Users,
} from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import {
  deleteSalarySlip,
  exportSalarySlipsBackup,
  fetchSalarySlips,
  importSalarySlipsBackup,
} from '../services/api';

const MONTH_NAMES = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

export function SalarySlipHistoryPage() {
  const navigate = useNavigate();
  const [slips, setSlips] = useState<SavedSalarySlip[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);
  const [search, setSearch] = useState<string>('');
  const [selectedMonth, setSelectedMonth] = useState<string>('');
  const [selectedYear, setSelectedYear] = useState<string>('');
  const [deleteId, setDeleteId] = useState<string | null>(null);
  const [isDeleting, setIsDeleting] = useState<boolean>(false);
  const [previewSlip, setPreviewSlip] = useState<SavedSalarySlip | null>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);

  const handleExportBackup = async () => {
    try {
      const json = await exportSalarySlipsBackup();
      const blob = new Blob([json], { type: 'application/json' });
      const url = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      link.download = `salary-slips-backup-${new Date().toISOString().slice(0, 10)}.json`;
      document.body.appendChild(link);
      link.click();
      document.body.removeChild(link);
      setTimeout(() => URL.revokeObjectURL(url), 10_000);
    } catch (err) {
      setError((err as Error).message || 'Gagal mengekspor data backup');
    }
  };

  const handleImportBackup = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const raw = await file.text();
      await importSalarySlipsBackup(raw);
      await loadHistory();
    } catch (err) {
      setError((err as Error).message || 'Gagal mengimpor file backup');
    } finally {
      e.target.value = '';
    }
  };

  const loadHistory = async () => {
    setIsLoading(true);
    setError(null);
    try {
      const res = await fetchSalarySlips({
        search: search || undefined,
        month: selectedMonth ? Number.parseInt(selectedMonth, 10) : undefined,
        year: selectedYear ? Number.parseInt(selectedYear, 10) : undefined,
        limit: 100,
      });
      setSlips(res.data);
    } catch (err: unknown) {
      setError((err as Error).message || 'Gagal memuat riwayat slip gaji');
    } finally {
      setIsLoading(false);
    }
  };

  // biome-ignore lint/correctness/useExhaustiveDependencies: Load history when query params change
  useEffect(() => {
    loadHistory();
  }, [search, selectedMonth, selectedYear]);

  const handleDelete = async () => {
    if (!deleteId) return;
    setIsDeleting(true);
    try {
      await deleteSalarySlip(deleteId);
      setSlips((prev) => prev.filter((s) => s.id !== deleteId));
      setDeleteId(null);
    } catch (err: unknown) {
      alert((err as Error).message || 'Gagal menghapus slip gaji');
    } finally {
      setIsDeleting(false);
    }
  };

  const stats = useMemo(() => {
    const totalCount = slips.length;
    const totalNetSalary = slips.reduce((sum, s) => sum + s.netSalary, 0);
    const uniqueEmployees = new Set(slips.map((s) => s.employeeId)).size;

    return { totalCount, totalNetSalary, uniqueEmployees };
  }, [slips]);

  return (
    <div className="min-h-screen bg-dark-950 text-white selection:bg-emerald-500 selection:text-white pb-20">
      {/* Background Glow Effect */}
      <div className="fixed inset-0 overflow-hidden pointer-events-none">
        <div className="absolute -top-40 -left-40 w-96 h-96 bg-emerald-500/10 rounded-full blur-3xl" />
        <div className="absolute top-1/3 -right-40 w-96 h-96 bg-blue-500/10 rounded-full blur-3xl" />
      </div>

      <div className="relative z-10 max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-8">
        {/* Header */}
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 mb-8">
          <div>
            <div className="flex items-center gap-3 mb-2">
              <Link
                to="/salary-slip"
                className="p-2 text-dark-400 hover:text-white hover:bg-dark-800 rounded-xl transition"
                title="Kembali ke Generator Slip Gaji"
              >
                <ArrowLeft className="w-5 h-5" />
              </Link>
              <h1 className="text-3xl font-extrabold text-white tracking-tight flex items-center gap-3">
                <FileText className="w-8 h-8 text-emerald-400" />
                Riwayat Slip Gaji
              </h1>
            </div>
            <p className="text-dark-400 text-sm pl-10">
              Kelola dan lihat riwayat slip gaji yang tersimpan secara lokal di perangkat Anda (100%
              offline).
            </p>
          </div>

          <div className="flex items-center flex-wrap gap-3">
            <input
              ref={fileInputRef}
              type="file"
              accept="application/json,.json"
              onChange={handleImportBackup}
              className="hidden"
            />
            <button
              type="button"
              onClick={() => fileInputRef.current?.click()}
              className="flex items-center gap-2 px-3.5 py-2.5 bg-dark-900 border border-dark-700/50 hover:bg-dark-800 text-dark-300 hover:text-white rounded-xl transition text-sm font-medium"
              title="Impor Backup JSON"
            >
              <Upload className="w-4 h-4" />
              <span>Import</span>
            </button>
            <button
              type="button"
              onClick={handleExportBackup}
              disabled={slips.length === 0}
              className="flex items-center gap-2 px-3.5 py-2.5 bg-dark-900 border border-dark-700/50 hover:bg-dark-800 text-dark-300 hover:text-white rounded-xl transition text-sm font-medium disabled:opacity-40"
              title="Ekspor Backup JSON"
            >
              <Download className="w-4 h-4" />
              <span>Backup</span>
            </button>
            <button
              type="button"
              onClick={loadHistory}
              className="p-3 bg-dark-900 border border-dark-700/50 hover:bg-dark-800 text-dark-300 hover:text-white rounded-xl transition"
              title="Refresh Data"
            >
              <RefreshCw className={`w-5 h-5 ${isLoading ? 'animate-spin' : ''}`} />
            </button>
            <Link
              to="/salary-slip"
              className="flex items-center gap-2 px-5 py-3 rounded-xl font-semibold bg-emerald-500 hover:bg-emerald-600 text-white shadow-lg shadow-emerald-500/20 transition"
            >
              <Plus className="w-5 h-5" />
              Buat Slip Baru
            </Link>
          </div>
        </div>

        {/* Stats Section */}
        <div className="grid grid-cols-1 md:grid-cols-3 gap-5 mb-8">
          <div className="p-5 bg-dark-900/40 backdrop-blur-md border border-dark-700/50 rounded-2xl flex items-center gap-4">
            <div className="w-12 h-12 rounded-xl bg-emerald-500/10 border border-emerald-500/20 flex items-center justify-center text-emerald-400">
              <FileText className="w-6 h-6" />
            </div>
            <div>
              <p className="text-xs font-medium text-dark-400 uppercase tracking-wider">
                Total Slip
              </p>
              <p className="text-2xl font-extrabold text-white mt-0.5">{stats.totalCount}</p>
            </div>
          </div>

          <div className="p-5 bg-dark-900/40 backdrop-blur-md border border-dark-700/50 rounded-2xl flex items-center gap-4">
            <div className="w-12 h-12 rounded-xl bg-blue-500/10 border border-blue-500/20 flex items-center justify-center text-blue-400">
              <DollarSign className="w-6 h-6" />
            </div>
            <div>
              <p className="text-xs font-medium text-dark-400 uppercase tracking-wider">
                Total Gaji Bersih
              </p>
              <p className="text-2xl font-extrabold text-white mt-0.5">
                {formatRupiah(stats.totalNetSalary)}
              </p>
            </div>
          </div>

          <div className="p-5 bg-dark-900/40 backdrop-blur-md border border-dark-700/50 rounded-2xl flex items-center gap-4">
            <div className="w-12 h-12 rounded-xl bg-purple-500/10 border border-purple-500/20 flex items-center justify-center text-purple-400">
              <Users className="w-6 h-6" />
            </div>
            <div>
              <p className="text-xs font-medium text-dark-400 uppercase tracking-wider">
                Karyawan Unique
              </p>
              <p className="text-2xl font-extrabold text-white mt-0.5">{stats.uniqueEmployees}</p>
            </div>
          </div>
        </div>

        {/* Filter Controls */}
        <div className="p-4 bg-dark-900/60 backdrop-blur-md border border-dark-700/50 rounded-2xl mb-6 flex flex-col md:flex-row gap-4 justify-between items-center">
          <div className="relative flex-1 w-full">
            <Search className="w-5 h-5 absolute left-3.5 top-1/2 -translate-y-1/2 text-dark-400" />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Cari nama karyawan, ID karyawan, atau perusahaan..."
              className="w-full pl-11 pr-4 py-2.5 bg-dark-950/80 border border-dark-700/60 rounded-xl text-white placeholder:text-dark-500 focus:outline-none focus:border-emerald-500 transition text-sm"
            />
          </div>

          <div className="flex items-center gap-3 w-full md:w-auto">
            <select
              value={selectedMonth}
              aria-label="Filter Bulan"
              onChange={(e) => setSelectedMonth(e.target.value)}
              className="py-2.5 px-3 bg-dark-950/80 border border-dark-700/60 rounded-xl text-white text-sm focus:outline-none focus:border-emerald-500 transition"
            >
              <option value="">Semua Bulan</option>
              {MONTH_NAMES.map((m, idx) => (
                <option key={m} value={idx + 1}>
                  {m}
                </option>
              ))}
            </select>

            <select
              value={selectedYear}
              aria-label="Filter Tahun"
              onChange={(e) => setSelectedYear(e.target.value)}
              className="py-2.5 px-3 bg-dark-950/80 border border-dark-700/60 rounded-xl text-white text-sm focus:outline-none focus:border-emerald-500 transition"
            >
              <option value="">Semua Tahun</option>
              {Array.from({ length: 7 }, (_, i) => 2024 + i).map((y) => (
                <option key={y} value={y}>
                  {y}
                </option>
              ))}
            </select>
          </div>
        </div>

        {/* History Table / Card List */}
        {error && (
          <div className="p-4 bg-red-500/10 border border-red-500/30 rounded-2xl text-red-400 text-sm mb-6">
            ⚠️ {error}
          </div>
        )}

        {isLoading && (
          <div className="p-12 text-center bg-dark-900/30 border border-dark-800 rounded-2xl">
            <div className="w-8 h-8 border-2 border-emerald-500 border-t-transparent rounded-full animate-spin mx-auto mb-3" />
            <p className="text-dark-400 text-sm">Memuat data riwayat slip gaji...</p>
          </div>
        )}

        {!isLoading && slips.length === 0 && (
          <div className="p-12 text-center bg-dark-900/30 border border-dark-800 rounded-2xl">
            <FileText className="w-12 h-12 mx-auto text-dark-600 mb-3" />
            <h3 className="text-lg font-semibold text-white mb-1">Belum Ada Slip Gaji</h3>
            <p className="text-dark-400 text-sm max-w-md mx-auto mb-6">
              Tidak ada data slip gaji tersimpan yang sesuai dengan kriteria pencarian Anda.
            </p>
            <Link
              to="/salary-slip"
              className="inline-flex items-center gap-2 px-5 py-2.5 rounded-xl font-medium bg-emerald-500 hover:bg-emerald-600 text-white transition text-sm"
            >
              <Plus className="w-4 h-4" />
              Buat Slip Gaji Pertama
            </Link>
          </div>
        )}

        {!isLoading && slips.length > 0 && (
          <div className="overflow-x-auto bg-dark-900/40 border border-dark-700/50 rounded-2xl">
            <table className="w-full text-left text-sm">
              <thead className="bg-dark-900/80 border-b border-dark-700/50 text-dark-400 font-medium uppercase text-xs">
                <tr>
                  <th className="px-6 py-4">Karyawan</th>
                  <th className="px-6 py-4">Perusahaan</th>
                  <th className="px-6 py-4">Periode</th>
                  <th className="px-6 py-4 text-right">Gaji Bersih</th>
                  <th className="px-6 py-4 text-center">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-dark-800/50">
                {slips.map((slip) => (
                  <tr key={slip.id} className="hover:bg-dark-800/40 transition">
                    <td className="px-6 py-4">
                      <div className="font-semibold text-white">{slip.employeeName}</div>
                      <div className="text-xs text-dark-400">{slip.employeeId}</div>
                    </td>
                    <td className="px-6 py-4">
                      <div className="text-dark-200">{slip.companyName}</div>
                    </td>
                    <td className="px-6 py-4">
                      <div className="inline-flex items-center gap-1.5 px-3 py-1 bg-dark-800 border border-dark-700/50 rounded-full text-xs font-medium text-emerald-400">
                        <Calendar className="w-3.5 h-3.5" />
                        {MONTH_NAMES[slip.periodMonth - 1]} {slip.periodYear}
                      </div>
                    </td>
                    <td className="px-6 py-4 text-right">
                      <div className="font-extrabold text-emerald-400 text-base">
                        {formatRupiah(slip.netSalary)}
                      </div>
                      <div className="text-xs text-dark-400">
                        Gross: {formatRupiah(slip.grossSalary)}
                      </div>
                    </td>
                    <td className="px-6 py-4">
                      <div className="flex items-center justify-center gap-2">
                        <button
                          type="button"
                          onClick={() => setPreviewSlip(slip)}
                          className="p-2 text-dark-400 hover:text-emerald-400 hover:bg-emerald-500/10 rounded-lg transition"
                          title="Lihat Detail / Preview"
                        >
                          <Eye className="w-4 h-4" />
                        </button>
                        <button
                          type="button"
                          onClick={() =>
                            navigate({ to: '/salary-slip', search: { editId: slip.id } })
                          }
                          className="p-2 text-dark-400 hover:text-blue-400 hover:bg-blue-500/10 rounded-lg transition"
                          title="Edit Slip Gaji"
                        >
                          <Edit className="w-4 h-4" />
                        </button>
                        <button
                          type="button"
                          onClick={() => setDeleteId(slip.id)}
                          className="p-2 text-dark-400 hover:text-red-400 hover:bg-red-500/10 rounded-lg transition"
                          title="Hapus Slip Gaji"
                        >
                          <Trash2 className="w-4 h-4" />
                        </button>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Delete Confirmation Modal */}
      {deleteId && (
        <div className="fixed inset-0 bg-black/70 backdrop-blur-sm flex items-center justify-center z-50 p-4">
          <div className="bg-dark-900 border border-dark-700/80 rounded-2xl max-w-md w-full p-6 shadow-2xl">
            <h3 className="text-xl font-bold text-white mb-2">Hapus Slip Gaji?</h3>
            <p className="text-dark-300 text-sm mb-6">
              Apakah Anda yakin ingin menghapus data slip gaji ini? Tindakan ini tidak dapat
              dibatalkan.
            </p>
            <div className="flex justify-end gap-3">
              <button
                type="button"
                onClick={() => setDeleteId(null)}
                className="px-4 py-2 rounded-xl text-dark-300 hover:bg-dark-800 transition text-sm font-medium"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={handleDelete}
                disabled={isDeleting}
                className="px-4 py-2 rounded-xl bg-red-500 hover:bg-red-600 text-white transition text-sm font-medium flex items-center gap-2"
              >
                {isDeleting ? (
                  <div className="w-4 h-4 border-2 border-white border-t-transparent rounded-full animate-spin" />
                ) : (
                  <Trash2 className="w-4 h-4" />
                )}
                Hapus
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Preview Modal */}
      {previewSlip && (
        <div className="fixed inset-0 bg-black/80 backdrop-blur-md flex items-center justify-center z-50 p-4">
          <div className="bg-dark-900 border border-dark-700/80 rounded-2xl max-w-3xl w-full p-6 shadow-2xl max-h-[90vh] flex flex-col">
            <div className="flex items-center justify-between border-b border-dark-800 pb-4 mb-4">
              <div>
                <h3 className="text-xl font-bold text-white">Detail Slip Gaji</h3>
                <p className="text-xs text-dark-400">
                  {previewSlip.employeeName} ({previewSlip.employeeId}) — {previewSlip.companyName}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setPreviewSlip(null)}
                className="px-3 py-1.5 bg-dark-800 hover:bg-dark-700 text-dark-300 hover:text-white rounded-lg text-sm transition"
              >
                Tutup
              </button>
            </div>

            <div className="flex-1 overflow-y-auto space-y-4 text-sm pr-2">
              <div className="grid grid-cols-2 gap-4 bg-dark-950 p-4 rounded-xl border border-dark-800">
                <div>
                  <span className="text-xs text-dark-400 block">Periode</span>
                  <span className="font-semibold text-white">
                    {MONTH_NAMES[previewSlip.periodMonth - 1]} {previewSlip.periodYear}
                  </span>
                </div>
                <div>
                  <span className="text-xs text-dark-400 block">Template / Theme</span>
                  <span className="font-semibold text-white">
                    {previewSlip.templateId} ({previewSlip.theme})
                  </span>
                </div>
              </div>

              <div className="bg-dark-950 p-4 rounded-xl border border-dark-800">
                <h4 className="font-bold text-emerald-400 mb-2 border-b border-dark-800 pb-1">
                  Rincian Pendapatan (Gross)
                </h4>
                <div className="space-y-1.5 text-xs">
                  <div className="flex justify-between">
                    <span className="text-dark-300">Gaji Pokok</span>
                    <span className="font-mono text-white">
                      {formatRupiah(previewSlip.data.earnings.basicSalary)}
                    </span>
                  </div>
                  {previewSlip.data.earnings.positionAllowance > 0 && (
                    <div className="flex justify-between">
                      <span className="text-dark-300">Tunjangan Jabatan</span>
                      <span className="font-mono text-white">
                        {formatRupiah(previewSlip.data.earnings.positionAllowance)}
                      </span>
                    </div>
                  )}
                  {previewSlip.data.earnings.transportAllowance > 0 && (
                    <div className="flex justify-between">
                      <span className="text-dark-300">Tunjangan Transport</span>
                      <span className="font-mono text-white">
                        {formatRupiah(previewSlip.data.earnings.transportAllowance)}
                      </span>
                    </div>
                  )}
                  {previewSlip.data.earnings.mealAllowance > 0 && (
                    <div className="flex justify-between">
                      <span className="text-dark-300">Tunjangan Makan</span>
                      <span className="font-mono text-white">
                        {formatRupiah(previewSlip.data.earnings.mealAllowance)}
                      </span>
                    </div>
                  )}
                  <div className="flex justify-between border-t border-dark-800 pt-1.5 font-bold text-sm">
                    <span className="text-white">Total Gross Salary</span>
                    <span className="font-mono text-emerald-400">
                      {formatRupiah(previewSlip.grossSalary)}
                    </span>
                  </div>
                </div>
              </div>

              <div className="bg-dark-950 p-4 rounded-xl border border-dark-800">
                <h4 className="font-bold text-red-400 mb-2 border-b border-dark-800 pb-1">
                  Potongan (Deductions) & Take Home Pay
                </h4>
                <div className="space-y-1.5 text-xs">
                  <div className="flex justify-between border-t border-dark-800 pt-1.5 font-bold text-sm">
                    <span className="text-white">Total Gaji Bersih (Net)</span>
                    <span className="font-mono text-emerald-400 text-base">
                      {formatRupiah(previewSlip.netSalary)}
                    </span>
                  </div>
                </div>
              </div>
            </div>

            <div className="flex justify-between pt-4 border-t border-dark-800 mt-4">
              <button
                type="button"
                onClick={() => {
                  setPreviewSlip(null);
                  navigate({ to: '/salary-slip', search: { editId: previewSlip.id } });
                }}
                className="px-4 py-2 bg-blue-500/10 text-blue-400 hover:bg-blue-500/20 border border-blue-500/30 rounded-xl text-sm font-medium transition flex items-center gap-2"
              >
                <Edit className="w-4 h-4" />
                Edit Data Slip Ini
              </button>
              <button
                type="button"
                onClick={() => setPreviewSlip(null)}
                className="px-5 py-2 bg-emerald-500 text-white rounded-xl text-sm font-medium transition hover:bg-emerald-600"
              >
                Selesai
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
