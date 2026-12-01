import { ChevronLeft, ChevronRight, Download, FileText, FileUp, Pencil } from 'lucide-react';
import { type ChangeEvent, useEffect, useRef, useState } from 'react';
import { DocumentUploadLayout } from '@/components/DocumentUploadLayout';
import { PdfDropzone } from '@/components/PdfDropzone';
import { PdfViewer } from '@/components/PdfViewer';
import { ManualPdfWorkspace } from '@/pages/EditorPage';
import {
  createTaxPreview,
  readTaxPdf,
  type TaxDocumentKind,
  type TaxImport,
  uploadPdf,
} from '@/services/api';
import type { ExtractedPdfDocument } from '@/stores/editorStore';

const rupiah = new Intl.NumberFormat('id-ID');

function message(error: unknown) {
  if (error instanceof Error) return error.message;
  return typeof error === 'string' ? error : 'PDF tidak dapat diproses.';
}

function changedAmount(value: string, original: number | null) {
  return value && value !== String(original) ? value : undefined;
}

async function readManualDocument(file: File) {
  const { document } = await uploadPdf(file);
  if (!document?.pages.some((page) => page.textItems.some((item) => item.text.trim()))) {
    throw new Error('PDF ini tidak memiliki teks yang bisa diedit. Pilih PDF digital.');
  }
  return document;
}

function TaxPreview({
  file,
  totalPages,
  editLabel,
  onEdit,
  taxPayable,
  onManualEdit,
  busy,
}: {
  file: File;
  totalPages: number;
  editLabel: string;
  onEdit: () => void;
  taxPayable: number | null;
  onManualEdit: () => void;
  busy: boolean;
}) {
  const canvas = useRef<HTMLDivElement>(null);
  const [url, setUrl] = useState<string>();
  const [page, setPage] = useState(0);
  useEffect(() => {
    const next = URL.createObjectURL(file);
    setUrl(next);
    return () => URL.revokeObjectURL(next);
  }, [file]);

  const changePage = (number: number) => {
    setPage(number);
    canvas.current?.scrollTo({ top: 0 });
  };

  return (
    <section aria-label="Pratinjau PDF" className="space-y-3">
      <div className="liquid-glass tax-toolbar">
        <button type="button" className="liquid-control" disabled={busy} onClick={onEdit}>
          <Pencil size={18} aria-hidden="true" /> {editLabel}
        </button>
        <button type="button" className="liquid-control" disabled={busy} onClick={onManualEdit}>
          <Pencil size={18} aria-hidden="true" /> Edit manual
        </button>
        {totalPages > 1 && (
          <div className="flex items-center gap-2">
            <button
              type="button"
              className="liquid-control"
              aria-label="Halaman sebelumnya"
              disabled={page === 0}
              onClick={() => changePage(page - 1)}
            >
              <ChevronLeft size={18} aria-hidden="true" />
            </button>
            <span aria-live="polite" className="tabular-nums">
              {page + 1} / {totalPages}
            </span>
            <button
              type="button"
              className="liquid-control"
              aria-label="Halaman berikutnya"
              disabled={page + 1 === totalPages}
              onClick={() => changePage(page + 1)}
            >
              <ChevronRight size={18} aria-hidden="true" />
            </button>
          </div>
        )}
        {url && (
          <a className="liquid-button" href={url} download={file.name}>
            <Download size={18} aria-hidden="true" /> Unduh PDF
          </a>
        )}
      </div>
      {taxPayable !== null && (
        <dl className="liquid-glass tax-panel flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
          <dt className="text-sm text-slate-300">PPh terutang</dt>
          <dd className="text-lg font-semibold tabular-nums">Rp{rupiah.format(taxPayable)}</dd>
        </dl>
      )}
      <div ref={canvas} className="tax-canvas">
        <PdfViewer file={file} fitTo={canvas} standalonePage={page} readOnly />
      </div>
    </section>
  );
}

const emptyIncomeExtras = {
  otherIncome: '',
  foreignIncome: '',
  foreignCredit: '',
  originalForeignCredit: '',
};
type IncomeExtras = typeof emptyIncomeExtras;
type TaxSource = { file: File } & (
  | { data: TaxImport; autoError?: never; manualDocument?: never }
  | { data?: never; autoError: string; manualDocument: ExtractedPdfDocument }
);

function TaxPage({ kind }: { kind: TaxDocumentKind }) {
  const picker = useRef<HTMLInputElement>(null);
  const [source, setSource] = useState<TaxSource>();
  const [income, setIncome] = useState('');
  const [extra, setExtra] = useState(emptyIncomeExtras);
  const [extraOpen, setExtraOpen] = useState(false);
  const [assets, setAssets] = useState('');
  const [debt, setDebt] = useState('');
  const [yearEndOpen, setYearEndOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [preview, setPreview] = useState<{
    file: File;
    taxPayable: number | null;
    totalPages: number;
  }>();
  const [manual, setManual] = useState<{ file: File; document: ExtractedPdfDocument }>();
  const isSpt = kind === 'spt';
  const title = isSpt ? 'SPT Tahunan' : 'Bukti Potong A1';
  const incomeLabel = isSpt ? 'Penghasilan neto pekerjaan setahun' : 'Penghasilan bruto setahun';
  const description = isSpt
    ? 'Perbarui penghasilan dan perhitungan PPh pada PDF SPT Coretax.'
    : 'Perbarui penghasilan dan hitung ulang PPh 21 di PDF.';

  const load = async (file?: File | null) => {
    if (!file || busy) return;
    setBusy(true);
    setError('');
    try {
      const next: TaxSource = await readTaxPdf(file, kind).then(
        (data) => ({ file, data }),
        async (error: unknown) => ({
          file,
          autoError: message(error),
          manualDocument: await readManualDocument(file),
        }),
      );
      const data = next.data;
      setSource(next);
      setIncome(data?.income.toString() ?? '');
      setExtra({
        ...emptyIncomeExtras,
        otherIncome: data?.otherIncome?.toString() ?? '',
        foreignIncome: data?.foreignIncome?.toString() ?? '',
      });
      setExtraOpen(false);
      setAssets(data?.assets?.toString() ?? '');
      setDebt(data?.debt?.toString() ?? '');
      setYearEndOpen(false);
    } catch (error) {
      setError(message(error));
    } finally {
      setBusy(false);
    }
  };

  const onFileChange = (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.item(0);
    event.target.value = '';
    void load(file);
  };

  const calculate = async () => {
    if (!source?.data || busy) return;
    setBusy(true);
    setError('');
    try {
      const file = await createTaxPreview(source.file, kind, {
        income,
        assets: changedAmount(assets, source.data.assets),
        debt: changedAmount(debt, source.data.debt),
        otherIncome: changedAmount(extra.otherIncome, source.data.otherIncome),
        foreignIncome: changedAmount(extra.foreignIncome, source.data.foreignIncome),
        foreignCredit: extra.foreignCredit,
        originalForeignCredit: extra.originalForeignCredit,
      });
      const taxPayable = isSpt ? (await readTaxPdf(file, kind)).taxPayable : null;
      setPreview({ file, taxPayable, totalPages: source.data.totalPages });
    } catch (error) {
      setError(message(error));
    } finally {
      setBusy(false);
    }
  };

  const openManual = async () => {
    if (!source || busy) return;
    setBusy(true);
    setError('');
    try {
      const file = preview?.file ?? source.file;
      const document = source.manualDocument ?? (await readManualDocument(file));
      setManual({ file, document });
    } catch (error) {
      setError(message(error));
    } finally {
      setBusy(false);
    }
  };

  if (manual) {
    return <ManualPdfWorkspace {...manual} onClose={() => setManual(undefined)} />;
  }

  if (!source) {
    return (
      <DocumentUploadLayout title={title} description={description}>
        <PdfDropzone
          isLoading={busy}
          title={isSpt ? 'Unggah SPT Induk' : 'Unggah bukti potong'}
          description={
            isSpt
              ? 'Seret PDF SPT Induk Coretax ke sini atau pilih dari perangkat.'
              : 'Seret PDF 1721-A1 atau BPA1 ke sini atau pilih dari perangkat.'
          }
          onDrop={([file]) => void load(file)}
          onDropRejected={() => setError('Pilih satu file dengan format PDF.')}
        />
        {error && (
          <p className="tax-error mt-3 text-sm" role="alert">
            {error}
          </p>
        )}
      </DocumentUploadLayout>
    );
  }

  return (
    <div className="workspace-frame tax-workspace" data-accent="blue">
      <header className="tax-heading">
        <h1>{title}</h1>
        <p>{description}</p>
      </header>
      {busy && (
        <p role="status" className="text-sm text-slate-300">
          Memproses PDF…
        </p>
      )}
      {error && (
        <p role="alert" className="tax-error">
          {error}
        </p>
      )}
      {preview ? (
        <TaxPreview
          file={preview.file}
          taxPayable={preview.taxPayable}
          totalPages={preview.totalPages}
          editLabel={isSpt ? 'Ubah isian' : 'Ubah penghasilan'}
          onEdit={() => setPreview(undefined)}
          onManualEdit={openManual}
          busy={busy}
        />
      ) : (
        <form
          className="tax-form"
          onSubmit={(event) => {
            event.preventDefault();
            void calculate();
          }}
        >
          <div className="liquid-glass tax-panel flex flex-wrap items-center justify-between gap-4">
            <input
              ref={picker}
              hidden
              type="file"
              accept="application/pdf,.pdf"
              onChange={onFileChange}
            />
            <div className="flex min-w-0 basis-full items-center gap-3 sm:flex-1">
              <FileText size={22} className="shrink-0 text-primary-400" aria-hidden="true" />
              <div className="min-w-0">
                <p className="break-all text-sm font-semibold">{source.file.name}</p>
                <p className="text-sm text-slate-300">{source.data?.form ?? title}</p>
              </div>
            </div>
            <button
              type="button"
              className="liquid-control text-sm"
              disabled={busy}
              onClick={() => picker.current?.click()}
            >
              <FileUp size={18} aria-hidden="true" /> Ganti PDF sumber
            </button>
            <button
              type="button"
              className="liquid-control text-sm"
              disabled={busy}
              onClick={openManual}
            >
              <Pencil size={18} aria-hidden="true" /> Edit manual
            </button>
          </div>
          {source.data ? (
            <fieldset className="liquid-glass tax-panel space-y-4" disabled={busy}>
              <h2 className="text-lg font-semibold">Edit otomatis</h2>
              <div className="max-w-md">
                <TaxAmountInput
                  id="tax-income"
                  label={incomeLabel}
                  value={income}
                  onChange={setIncome}
                  hint="Masukkan nominal dalam rupiah tanpa titik atau koma."
                  required
                />
              </div>
              <AdditionalIncomeFields
                source={source.data}
                values={extra}
                open={extraOpen}
                setOpen={setExtraOpen}
                change={(key, value) => setExtra((previous) => ({ ...previous, [key]: value }))}
              />
              <YearEndFields
                source={source.data}
                assets={assets}
                debt={debt}
                setAssets={setAssets}
                setDebt={setDebt}
                open={yearEndOpen}
                setOpen={setYearEndOpen}
              />
              <button type="submit" className="liquid-button" disabled={busy || !income}>
                Pratinjau di PDF
              </button>
            </fieldset>
          ) : (
            <p role="status" className="tax-error">
              Edit otomatis tidak tersedia. {source.autoError}
            </p>
          )}
        </form>
      )}
    </div>
  );
}

function AdditionalIncomeFields({
  source,
  values,
  open,
  setOpen,
  change,
}: {
  source: TaxImport;
  values: IncomeExtras;
  open: boolean;
  setOpen: (open: boolean) => void;
  change: (key: keyof IncomeExtras, value: string) => void;
}) {
  if (source.otherIncome == null && source.foreignIncome == null) return null;
  const creditAvailable = source.foreignIncome != null && source.taxCredit != null;
  const existingCredit =
    creditAvailable && (source.foreignIncome ?? 0) > 0 && (source.taxCredit ?? 0) > 0;
  return (
    <details
      className="border-t border-white/15 pt-3"
      open={open}
      onToggle={(event) => setOpen(event.currentTarget.open)}
    >
      <summary className="min-h-11 cursor-pointer py-2 text-sm font-medium">
        Penghasilan lainnya
      </summary>
      <div className="grid gap-4 pb-2 sm:grid-cols-2">
        {source.otherIncome != null && (
          <TaxAmountInput
            id="tax-other-income"
            label="Penghasilan neto dalam negeri lainnya"
            value={values.otherIncome}
            onChange={(value) => change('otherIncome', value)}
          />
        )}
        {source.foreignIncome != null && (
          <TaxAmountInput
            id="tax-foreign-income"
            label="Penghasilan neto luar negeri"
            value={values.foreignIncome}
            onChange={(value) => change('foreignIncome', value)}
          />
        )}
        {creditAvailable && (
          <TaxAmountInput
            id="tax-foreign-credit"
            label="Pajak luar negeri yang boleh dikreditkan"
            value={values.foreignCredit}
            onChange={(value) => change('foreignCredit', value)}
            hint="Opsional. Isi kredit PPh 24 dalam rupiah."
          />
        )}
        {existingCredit && (
          <TaxAmountInput
            id="tax-original-foreign-credit"
            label="Kredit PPh 24 yang sudah tercantum"
            value={values.originalForeignCredit}
            onChange={(value) => change('originalForeignCredit', value)}
            hint="Saat mengubah penghasilan atau kredit, isi 0 jika PDF belum memuat PPh 24."
          />
        )}
      </div>
    </details>
  );
}

function YearEndFields({
  source,
  assets,
  debt,
  setAssets,
  setDebt,
  open,
  setOpen,
}: {
  source: Pick<TaxImport, 'assets' | 'debt'>;
  assets: string;
  debt: string;
  setAssets: (value: string) => void;
  setDebt: (value: string) => void;
  open: boolean;
  setOpen: (open: boolean) => void;
}) {
  if (source.assets == null && source.debt == null) return null;
  return (
    <details
      className="border-t border-white/15 pt-3"
      open={open}
      onToggle={(event) => setOpen(event.currentTarget.open)}
    >
      <summary className="min-h-11 cursor-pointer py-2 text-sm font-medium">
        Harta & utang akhir tahun
      </summary>
      <div className="grid gap-4 pb-2 sm:grid-cols-2">
        {source.assets != null && (
          <TaxAmountInput
            id="tax-assets"
            label="Total harta akhir tahun"
            value={assets}
            onChange={setAssets}
          />
        )}
        {source.debt != null && (
          <TaxAmountInput
            id="tax-debt"
            label="Total utang akhir tahun"
            value={debt}
            onChange={setDebt}
          />
        )}
      </div>
    </details>
  );
}

function TaxAmountInput({
  id,
  label,
  value,
  onChange,
  hint = 'Kosongkan untuk memakai nilai di PDF.',
  required = false,
}: {
  id: string;
  label: string;
  value: string;
  hint?: string;
  required?: boolean;
  onChange: (value: string) => void;
}) {
  return (
    <div className="space-y-2">
      <label htmlFor={id} className="block text-sm font-medium">
        {label}
      </label>
      <input
        id={id}
        className="tax-input"
        value={value}
        inputMode="numeric"
        maxLength={16}
        required={required}
        aria-describedby={`${id}-hint`}
        onChange={(event) => {
          if (/^\d*$/.test(event.target.value)) onChange(event.target.value);
        }}
      />
      <p id={`${id}-hint`} className="text-sm text-slate-300">
        {value ? `Rp${rupiah.format(Number(value))}` : hint}
      </p>
    </div>
  );
}

export function SptPage() {
  return <TaxPage kind="spt" />;
}
export function A1Page() {
  return <TaxPage kind="a1" />;
}
