import { Plus, Trash2 } from 'lucide-react';
import { type FormEvent, useEffect, useRef, useState } from 'react';
import { GlassDialog } from '@/components/layout/GlassDialog';
import {
  makeStatementBulkEditPdf,
  readStatementBulkEdit,
  type StatementBulkEditPreview,
  type StatementIncomeKind,
} from '@/services/api';

const incomeKinds: { value: StatementIncomeKind; label: string }[] = [
  { value: 'adsense', label: 'AdSense / YouTube' },
  { value: 'salary', label: 'Gaji' },
];

interface IncomeDraft {
  id: number;
  rowId: string;
  kind: StatementIncomeKind | '';
  amount: string;
}

const openingAmount = /^(-?)([0-9]{1,12})(?:[,.]([0-9]{1,2}))?$/;

function displayAmount(input: string, currency: string) {
  const [, sign, whole, cents = ''] = openingAmount.exec(input.trim()) ?? [];
  if (whole === undefined) return null;
  const group = currency === 'USD' ? ',' : '.';
  const decimal = currency === 'USD' ? '.' : ',';
  const integer = whole.replace(/^0+(?=[0-9])/, '').replace(/\B(?=(\d{3})+(?!\d))/g, group);
  const prefix = currency === 'IDR' ? 'Rp' : `${currency} `;
  return `${prefix}${sign}${integer}${decimal}${cents.padEnd(2, '0')}`;
}

function groupLabel(group: StatementBulkEditPreview['groups'][number]) {
  return [
    group.bank,
    group.currency,
    group.period,
    group.accountSuffix ? `••${group.accountSuffix}` : null,
    `Hal. ${group.firstPage}`,
  ]
    .filter(Boolean)
    .join(' · ');
}

export interface StatementBulkEditSettings {
  groupId?: number;
  openingBalance: string;
  debitMultiplier: string;
  creditMultiplier: string;
  incomes: IncomeDraft[];
}

interface Props {
  file: File;
  password: string | null;
  settings?: StatementBulkEditSettings;
  onDismiss: () => void;
  onPreview: (pdf: File, settings: StatementBulkEditSettings, firstPage?: number) => void;
}

export function StatementBulkEditDialog({ file, password, settings, onDismiss, onPreview }: Props) {
  const [source, setSource] = useState<StatementBulkEditPreview>();
  const [input, setInput] = useState<StatementBulkEditSettings>(
    settings ?? { openingBalance: '', debitMultiplier: '1', creditMultiplier: '1', incomes: [] },
  );
  const [status, setStatus] = useState<'reading' | 'ready' | 'preparing'>('reading');
  const [error, setError] = useState('');
  const mounted = useRef(false);
  const nextIncomeId = useRef(1 + Math.max(0, ...(settings?.incomes.map(({ id }) => id) ?? [])));
  const selectedGroup = input.groupId ?? (source?.groups.length === 1 ? source.groupId : undefined);
  const active = source?.groupId === selectedGroup ? source : undefined;
  const group = source?.groups.find(({ id }) => id === selectedGroup);
  const firstPage = active?.groups[1] && group?.firstPage;
  const currency = group?.currency ?? 'IDR';
  const formattedOpening = displayAmount(input.openingBalance, currency);

  useEffect(() => {
    let active = true;
    mounted.current = true;
    readStatementBulkEdit(
      file,
      password,
      input.groupId === undefined ? null : { groupId: input.groupId },
    )
      .then((result) => {
        if (!active) return;
        setSource(result);
        setInput((current) => ({
          ...current,
          openingBalance: current.openingBalance || result.originalOpening.replace(/\./g, ''),
        }));
      })
      .catch((err: unknown) => {
        if (active) setError(err instanceof Error ? err.message : String(err));
      })
      .finally(() => {
        if (active) setStatus('ready');
      });
    return () => {
      active = false;
      mounted.current = false;
    };
  }, [file, password, input.groupId]);

  const changeGroup = (value: string) => {
    setStatus('reading');
    setError('');
    setInput({
      groupId: value ? Number(value) : undefined,
      openingBalance: '',
      debitMultiplier: '1',
      creditMultiplier: '1',
      incomes: [],
    });
  };

  const changeInput = (
    name: 'openingBalance' | 'debitMultiplier' | 'creditMultiplier',
    value: string,
  ) => {
    setInput((current) => ({ ...current, [name]: value }));
    setError('');
  };

  const changeIncome = (id: number, update: Partial<Omit<IncomeDraft, 'id'>>) => {
    setInput((current) => ({
      ...current,
      incomes: current.incomes.map((income) =>
        income.id === id ? { ...income, ...update } : income,
      ),
    }));
    setError('');
  };

  const changeIncomes = (incomes: IncomeDraft[]) => {
    setInput((current) => ({ ...current, incomes }));
    setError('');
  };

  // MVP: the shared engine returns no income candidates unless enabled for development.
  const candidates = active?.rows.filter((row) => row.canConvertToIncome) ?? [];
  const incomeDrafts = candidates.length > 0 ? input.incomes : [];
  const selectedRows = new Set(incomeDrafts.map((income) => income.rowId));

  const preview = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (status !== 'ready' || !active) return;
    if (!formattedOpening) {
      setError('Masukkan saldo awal tanpa pemisah ribuan, misalnya 1500000 atau 4085,99.');
      return;
    }
    const incomes = incomeDrafts.flatMap(({ rowId, kind, amount }) =>
      rowId && kind && amount.trim() ? [{ rowId: Number(rowId), kind, amount }] : [],
    );
    if (incomes.length !== incomeDrafts.length) {
      setError('Pilih jenis penghasilan dan baris debit, lalu isi nominal final.');
      return;
    }
    setStatus('preparing');
    setError('');
    try {
      const pdf = await makeStatementBulkEditPdf(file, password, {
        groupId: active.groupId,
        openingBalance: input.openingBalance,
        debitMultiplier: Number(input.debitMultiplier),
        creditMultiplier: Number(input.creditMultiplier),
        ...(incomes.length > 0 ? { incomes } : {}),
      });
      if (mounted.current)
        onPreview(pdf, { ...input, groupId: active.groupId, incomes: incomeDrafts }, firstPage);
    } catch (err) {
      if (mounted.current) {
        setError(err instanceof Error ? err.message : String(err));
        setStatus('ready');
      }
    }
  };

  return (
    <GlassDialog title="Edit transaksi otomatis" onDismiss={onDismiss} size="large" focusHeading>
      {status === 'reading' && <p role="status">Memeriksa tabel dan saldo asli…</p>}
      <form onSubmit={preview} className="space-y-4">
        {source && source.groups.length > 1 && (
          <label className="block space-y-1 text-sm">
            <span>Rekening, periode, dan mata uang</span>
            <select
              className="input-premium truncate"
              value={input.groupId ?? ''}
              onChange={(event) => changeGroup(event.target.value)}
              disabled={status === 'preparing'}
            >
              <option value="">Pilih kelompok</option>
              {source.groups.map((group) => (
                <option key={group.id} value={group.id}>
                  {groupLabel(group)}
                </option>
              ))}
            </select>
          </label>
        )}
        {active && (
          <>
            <p className="text-sm text-dark-200">
              {active.rows.length} transaksi terdeteksi. Saldo awal{' '}
              {displayAmount(active.originalOpening.replace(/\./g, ''), currency)} dan saldo akhir{' '}
              {displayAmount(active.originalClosing.replace(/\./g, ''), currency)}.
            </p>
            <fieldset
              disabled={status !== 'ready'}
              className="grid grid-cols-2 gap-3 sm:grid-cols-3"
            >
              <label className="col-span-2 space-y-1 text-sm sm:col-span-1">
                <span>Saldo awal baru ({currency})</span>
                <input
                  type="text"
                  inputMode="decimal"
                  aria-describedby="statement-opening-format"
                  required
                  className="input-premium"
                  value={input.openingBalance}
                  onChange={(e) => changeInput('openingBalance', e.target.value)}
                />
                <span id="statement-opening-format" className="block text-xs text-dark-200">
                  {formattedOpening ?? 'Ketik tanpa pemisah ribuan, misalnya 1500000 atau 4085,99.'}
                </span>
              </label>
              <label className="space-y-1 text-sm">
                <span>Pengali debit</span>
                <input
                  type="number"
                  min={0}
                  step={1}
                  required
                  className="input-premium"
                  value={input.debitMultiplier}
                  onChange={(e) => changeInput('debitMultiplier', e.target.value)}
                />
              </label>
              <label className="space-y-1 text-sm">
                <span>Pengali kredit</span>
                <input
                  type="number"
                  min={0}
                  step={1}
                  required
                  className="input-premium"
                  value={input.creditMultiplier}
                  onChange={(e) => changeInput('creditMultiplier', e.target.value)}
                />
              </label>
            </fieldset>
            {candidates.length > 0 && (
              <fieldset
                disabled={status !== 'ready'}
                className="space-y-3 border-t border-dark-600/60 pt-3"
              >
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <h3 className="font-semibold text-dark-100">
                    Penghasilan{' '}
                    <span className="text-sm font-normal text-dark-300">(opsional)</span>
                  </h3>
                  {input.incomes.length < candidates.length && (
                    <button
                      type="button"
                      className="liquid-control inline-flex items-center gap-2 text-sm"
                      onClick={() =>
                        changeIncomes([
                          ...input.incomes,
                          { id: nextIncomeId.current++, rowId: '', kind: '', amount: '' },
                        ])
                      }
                    >
                      <Plus size={16} aria-hidden="true" /> Tambah penghasilan
                    </button>
                  )}
                </div>
                {input.incomes.map((income, index) => (
                  <fieldset
                    key={income.id}
                    aria-label={`Penghasilan ${index + 1}`}
                    className="min-w-0 space-y-3 rounded-2xl border border-dark-600/60 p-3"
                  >
                    <div className="grid gap-3 sm:grid-cols-3">
                      <label className="min-w-0 space-y-1 text-sm">
                        <span>Jenis penghasilan</span>
                        <select
                          required
                          className="input-premium"
                          value={income.kind}
                          onChange={(e) =>
                            changeIncome(income.id, {
                              kind:
                                incomeKinds.find(({ value }) => value === e.target.value)?.value ??
                                '',
                            })
                          }
                        >
                          <option value="">Pilih jenis</option>
                          {incomeKinds.map(({ value, label }) => (
                            <option key={value} value={value}>
                              {label}
                            </option>
                          ))}
                        </select>
                      </label>
                      <label className="block min-w-0 space-y-1 text-sm sm:col-span-2">
                        <span>Baris debit</span>
                        <select
                          required
                          className="input-premium truncate"
                          value={income.rowId}
                          onChange={(e) => changeIncome(income.id, { rowId: e.target.value })}
                        >
                          <option value="">Pilih baris debit</option>
                          {candidates
                            .filter(
                              ({ id }) =>
                                String(id) === income.rowId || !selectedRows.has(String(id)),
                            )
                            .map((row) => (
                              <option key={row.id} value={row.id}>
                                {row.description} · {row.date} · Hal. {row.page} ·{' '}
                                {displayAmount(row.originalDebit.replace(/\./g, ''), currency)}
                              </option>
                            ))}
                        </select>
                      </label>
                    </div>
                    <label className="block space-y-1 text-sm">
                      <span>Nominal final (Rp)</span>
                      <input
                        required
                        type="text"
                        inputMode="decimal"
                        maxLength={32}
                        className="input-premium"
                        value={income.amount}
                        onChange={(e) => changeIncome(income.id, { amount: e.target.value })}
                      />
                    </label>
                    <button
                      type="button"
                      className="liquid-control inline-flex items-center gap-2 text-sm"
                      onClick={() =>
                        changeIncomes(input.incomes.filter(({ id }) => id !== income.id))
                      }
                    >
                      <Trash2 size={16} aria-hidden="true" /> Hapus penghasilan
                    </button>
                  </fieldset>
                ))}
              </fieldset>
            )}
          </>
        )}
        {error && (
          <p className="rounded-xl bg-red-500/15 p-3 text-sm text-red-200" role="alert">
            {error}
          </p>
        )}
        <div className="mt-4 flex flex-wrap justify-end gap-2 border-t border-dark-600/60 pt-3">
          <button type="button" className="liquid-control text-sm" onClick={onDismiss}>
            Tutup
          </button>
          {source && (
            <button
              className="liquid-button text-sm"
              type="submit"
              disabled={status !== 'ready' || !active}
            >
              {status === 'preparing' ? 'Menyiapkan PDF…' : 'Pratinjau di PDF'}
            </button>
          )}
        </div>
      </form>
    </GlassDialog>
  );
}
