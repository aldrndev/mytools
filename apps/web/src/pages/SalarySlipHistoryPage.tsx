import type { SavedSalarySlip } from '@pdf-editor/shared';
import { formatRupiah } from '@pdf-editor/shared';
import { Link, useNavigate } from '@tanstack/react-router';
import {
  Calendar,
  Download,
  Edit,
  Eye,
  FileText,
  Plus,
  RefreshCw,
  Search,
  Trash2,
  Upload,
} from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { GlassDialog } from '@/components/layout/GlassDialog';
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
    <section className="workspace-frame py-8 sm:py-12" data-accent="mint">
      <div>
        <header className="tool-heading flex flex-wrap items-end justify-between gap-4">
          <div>
            <h1>Riwayat slip gaji</h1>
            <p className="mt-3 text-dark-200">Cari slip tersimpan atau kelola cadangan JSON.</p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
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
              className="liquid-control text-sm"
              title="Impor Backup JSON"
            >
              <Upload className="w-4 h-4" />
              <span>Impor</span>
            </button>
            <button
              type="button"
              onClick={handleExportBackup}
              disabled={slips.length === 0}
              className="liquid-control text-sm disabled:opacity-40"
              title="Ekspor Backup JSON"
            >
              <Download className="w-4 h-4" />
              <span>Ekspor</span>
            </button>
            <button
              type="button"
              onClick={loadHistory}
              className="liquid-control px-0"
              aria-label="Muat ulang riwayat"
            >
              <RefreshCw className={`w-5 h-5 ${isLoading ? 'animate-spin' : ''}`} />
            </button>
            <Link to="/salary-slip" className="liquid-button text-sm">
              <Plus className="w-5 h-5" />
              Buat slip
            </Link>
          </div>
        </header>

        {/* Filter Controls */}
        <div className="liquid-glass mb-4 flex flex-col items-center gap-2 rounded-[24px] p-3 sm:flex-row">
          <div className="relative flex-1 w-full">
            <Search className="w-5 h-5 absolute left-3.5 top-1/2 -translate-y-1/2 text-dark-400" />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              aria-label="Cari nama, ID, atau perusahaan"
              placeholder="Cari slip gaji"
              className="input-premium-with-icon"
            />
          </div>

          <div className="grid w-full grid-cols-2 gap-2 sm:w-auto">
            <select
              value={selectedMonth}
              aria-label="Filter Bulan"
              onChange={(e) => setSelectedMonth(e.target.value)}
              className="input-premium min-w-0 px-3"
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
              className="input-premium min-w-0 px-3"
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
          <div
            role="alert"
            className="p-4 bg-red-500/10 border border-red-500/30 rounded-2xl text-red-400 text-sm mb-6"
          >
            {error}
          </div>
        )}

        {isLoading && (
          <div className="glass-card p-12 text-center">
            <div className="w-8 h-8 border-2 border-emerald-500 border-t-transparent rounded-full animate-spin mx-auto mb-3" />
            <p role="status" className="text-dark-400 text-sm">
              Memuat riwayat…
            </p>
          </div>
        )}

        {!isLoading && !error && slips.length === 0 && (
          <div className="glass-card px-4 py-12 text-center sm:py-16">
            <span className="tool-icon mx-auto mb-4">
              <FileText size={24} aria-hidden="true" />
            </span>
            {search || selectedMonth || selectedYear ? (
              <>
                <h2 className="text-lg font-semibold">Slip tidak ditemukan</h2>
                <button
                  type="button"
                  className="liquid-control mt-4 text-sm"
                  onClick={() => {
                    setSearch('');
                    setSelectedMonth('');
                    setSelectedYear('');
                  }}
                >
                  Reset filter
                </button>
              </>
            ) : (
              <>
                <h2 className="text-lg font-semibold">Belum ada slip gaji</h2>
                <p className="mt-2 text-sm text-dark-200">
                  Slip yang Anda simpan akan muncul di sini.
                </p>
              </>
            )}
          </div>
        )}

        {!isLoading && slips.length > 0 && (
          <>
            <p className="mb-3 text-sm text-dark-300">
              {stats.totalCount} slip · {stats.uniqueEmployees} karyawan · Total bersih{' '}
              {formatRupiah(stats.totalNetSalary)}
            </p>
            <div className="glass-card overflow-x-auto">
              <table className="w-full table-fixed text-left text-sm md:table-auto">
                <thead className="bg-dark-900/80 border-b border-dark-700/50 text-dark-400 font-medium uppercase text-xs">
                  <tr>
                    <th scope="col" className="px-3 py-3 md:px-6">
                      Karyawan
                    </th>
                    <th scope="col" className="hidden px-6 py-3 md:table-cell">
                      Perusahaan
                    </th>
                    <th scope="col" className="hidden px-6 py-3 md:table-cell">
                      Periode
                    </th>
                    <th scope="col" className="hidden px-6 py-3 text-right md:table-cell">
                      Gaji Bersih
                    </th>
                    <th
                      scope="col"
                      className="w-19 px-2 py-3 text-center min-[360px]:w-36 md:w-auto md:px-6"
                    >
                      Aksi
                    </th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-dark-800/50">
                  {slips.map((slip) => (
                    <tr key={slip.id} className="hover:bg-dark-800/40 transition">
                      <td className="px-3 py-3 break-words md:px-6">
                        <div className="font-semibold text-white">{slip.employeeName}</div>
                        <div className="text-xs text-dark-400">{slip.employeeId}</div>
                        <div className="mt-1 space-y-0.5 md:hidden">
                          <div className="text-dark-200">{slip.companyName}</div>
                          <div className="text-xs text-dark-300">
                            {MONTH_NAMES[slip.periodMonth - 1]} {slip.periodYear}
                          </div>
                          <div className="font-semibold text-emerald-400">
                            {formatRupiah(slip.netSalary)}
                          </div>
                        </div>
                      </td>
                      <td className="hidden px-6 py-3 break-words md:table-cell">
                        <div className="text-dark-200">{slip.companyName}</div>
                      </td>
                      <td className="hidden px-6 py-3 md:table-cell">
                        <div className="inline-flex items-center gap-1.5 px-3 py-1 bg-dark-800 border border-dark-700/50 rounded-full text-xs font-medium text-emerald-400">
                          <Calendar className="w-3.5 h-3.5" />
                          {MONTH_NAMES[slip.periodMonth - 1]} {slip.periodYear}
                        </div>
                      </td>
                      <td className="hidden px-6 py-3 text-right md:table-cell">
                        <div className="font-extrabold text-emerald-400 text-base">
                          {formatRupiah(slip.netSalary)}
                        </div>
                        <div className="text-xs text-dark-400">
                          Bruto {formatRupiah(slip.grossSalary)}
                        </div>
                      </td>
                      <td className="px-2 py-3 md:px-6">
                        <div className="flex flex-wrap items-center justify-center">
                          <button
                            type="button"
                            onClick={() => setPreviewSlip(slip)}
                            className="grid size-11 place-items-center text-dark-300 hover:text-emerald-400 hover:bg-emerald-500/10 rounded-lg transition"
                            aria-label="Lihat detail slip"
                          >
                            <Eye className="w-4 h-4" />
                          </button>
                          <button
                            type="button"
                            onClick={() =>
                              navigate({ to: '/salary-slip', search: { editId: slip.id } })
                            }
                            className="grid size-11 place-items-center text-dark-300 hover:text-blue-400 hover:bg-blue-500/10 rounded-lg transition"
                            aria-label="Edit slip gaji"
                          >
                            <Edit className="w-4 h-4" />
                          </button>
                          <button
                            type="button"
                            onClick={() => setDeleteId(slip.id)}
                            className="grid size-11 place-items-center text-dark-300 hover:text-red-400 hover:bg-red-500/10 rounded-lg transition"
                            aria-label="Hapus slip gaji"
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
          </>
        )}
      </div>

      {deleteId && (
        <GlassDialog
          title="Hapus slip gaji?"
          onDismiss={() => {
            if (!isDeleting) setDeleteId(null);
          }}
        >
          <p className="mb-6 text-sm leading-relaxed text-dark-200">
            Slip ini akan dihapus permanen dari riwayat di perangkat ini.
          </p>
          <div className="flex flex-wrap justify-end gap-2">
            <button
              type="button"
              onClick={() => setDeleteId(null)}
              disabled={isDeleting}
              className="liquid-control text-sm disabled:opacity-45"
            >
              Batal
            </button>
            <button
              type="button"
              onClick={handleDelete}
              disabled={isDeleting}
              className="liquid-control bg-red-500/15 text-sm text-red-200 disabled:opacity-45"
            >
              <Trash2 className="size-4" aria-hidden="true" />
              {isDeleting ? 'Menghapus…' : 'Hapus slip'}
            </button>
          </div>
        </GlassDialog>
      )}

      {previewSlip && (
        <GlassDialog
          title="Detail slip gaji"
          onDismiss={() => setPreviewSlip(null)}
          size="large"
          focusHeading
        >
          <p className="mb-4 break-words text-sm text-dark-200">
            {previewSlip.employeeName} ({previewSlip.employeeId}) · {previewSlip.companyName}
          </p>
          <div className="space-y-4 text-sm">
            <div className="grid grid-cols-2 gap-4 bg-dark-950 p-4 rounded-xl border border-dark-800">
              <div>
                <span className="text-xs text-dark-400 block">Periode</span>
                <span className="font-semibold text-white">
                  {MONTH_NAMES[previewSlip.periodMonth - 1]} {previewSlip.periodYear}
                </span>
              </div>
              <div>
                <span className="text-xs text-dark-400 block">Templat dan tema</span>
                <span className="font-semibold text-white">
                  {previewSlip.templateId} ({previewSlip.theme})
                </span>
              </div>
            </div>

            <div className="bg-dark-950 p-4 rounded-xl border border-dark-800">
              <h4 className="font-bold text-emerald-400 mb-2 border-b border-dark-800 pb-1">
                Rincian pendapatan bruto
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
                  <span className="text-white">Total gaji bruto</span>
                  <span className="font-mono text-emerald-400">
                    {formatRupiah(previewSlip.grossSalary)}
                  </span>
                </div>
              </div>
            </div>

            <div className="bg-dark-950 p-4 rounded-xl border border-dark-800">
              <h4 className="font-bold text-red-400 mb-2 border-b border-dark-800 pb-1">
                Potongan dan gaji bersih
              </h4>
              <div className="space-y-1.5 text-xs">
                <div className="flex justify-between border-t border-dark-800 pt-1.5 font-bold text-sm">
                  <span className="text-white">Total gaji bersih</span>
                  <span className="font-mono text-emerald-400 text-base">
                    {formatRupiah(previewSlip.netSalary)}
                  </span>
                </div>
              </div>
            </div>
          </div>

          <div className="mt-4 flex flex-wrap justify-between gap-2 border-t border-dark-600/60 pt-4">
            <button
              type="button"
              onClick={() => {
                setPreviewSlip(null);
                navigate({ to: '/salary-slip', search: { editId: previewSlip.id } });
              }}
              className="liquid-control text-sm"
            >
              <Edit className="w-4 h-4" />
              Edit data slip
            </button>
            <button
              type="button"
              onClick={() => setPreviewSlip(null)}
              className="liquid-button text-sm"
            >
              Selesai
            </button>
          </div>
        </GlassDialog>
      )}
    </section>
  );
}
