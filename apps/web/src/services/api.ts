import type {
  CreateSalarySlipRequest,
  ListSalarySlipsQuery,
  SavedSalarySlip,
  UpdateSalarySlipRequest,
} from '@pdf-editor/shared';
import {
  calculateAllDeductions,
  calculateGrossSalary,
  calculateNetSalary,
  SavedSalarySlipSchema,
} from '@pdf-editor/shared';
import { get, set } from 'idb-keyval';
import * as pdfjsLib from 'pdfjs-dist';
import pdfWorker from 'pdfjs-dist/build/pdf.worker.min.mjs?url';
import type {
  TextItem as PdfJsTextItem,
  TextMarkedContent,
} from 'pdfjs-dist/types/src/display/api';
import { z } from 'zod';
import type { PdfDocument } from '@/stores/editorStore';
import initWasm, {
  editPdfBytes,
  editTaxPdf,
  exportStatementEdits,
  inspectTaxPdf,
  previewStatementJson,
} from '@/wasm/pdf_editor_core/pdf_editor_core.js';
import wasmUrl from '@/wasm/pdf_editor_core/pdf_editor_core_bg.wasm?url';

pdfjsLib.GlobalWorkerOptions.workerSrc = pdfWorker;

const MAX_PDF_FILE_SIZE = 50 * 1024 * 1024; // 50MB
const SALARY_SLIPS_IDB_KEY = 'offline-salary-slip-records-v1';

let wasmInitPromise: Promise<unknown> | null = null;

async function ensureWasmInitialized(): Promise<void> {
  if (!wasmInitPromise) {
    wasmInitPromise = initWasm({ module_or_path: wasmUrl }).catch((err) => {
      wasmInitPromise = null;
      throw err;
    });
  }
  await wasmInitPromise;
}

export type TaxDocumentKind = 'spt' | 'a1';

const taxImportSchema = z.object({
  form: z.string(),
  income: z.number().int().nonnegative(),
  totalPages: z.number().int().positive(),
  assets: z.number().int().nonnegative().nullable(),
  debt: z.number().int().nonnegative().nullable(),
  otherIncome: z.number().int().nonnegative().nullable(),
  foreignIncome: z.number().int().nonnegative().nullable(),
  taxCredit: z.number().int().nonnegative().nullable(),
  taxPayable: z.number().int().nonnegative().nullable(),
});

export type TaxImport = z.infer<typeof taxImportSchema>;

export async function readTaxPdf(file: File, kind: TaxDocumentKind): Promise<TaxImport> {
  if (file.size > MAX_PDF_FILE_SIZE) throw new Error('Ukuran PDF maksimal 50 MB.');
  await ensureWasmInitialized();
  const bytes = new Uint8Array(await file.arrayBuffer());
  return taxImportSchema.parse(JSON.parse(inspectTaxPdf(bytes, kind)));
}

export async function createTaxPreview(
  source: File,
  kind: TaxDocumentKind,
  inputs: {
    income: string;
    assets?: string;
    debt?: string;
    otherIncome?: string;
    foreignIncome?: string;
    foreignCredit?: string;
    originalForeignCredit?: string;
  },
): Promise<File> {
  await ensureWasmInitialized();
  const bytes = editTaxPdf(
    new Uint8Array(await source.arrayBuffer()),
    JSON.stringify({ kind, ...inputs }),
  );
  return new File([new Uint8Array(bytes)], `edited-${source.name}`, { type: 'application/pdf' });
}

export type StatementIncomeKind = 'adsense' | 'salary';

export interface StatementIncomeInput {
  rowId: number;
  kind: StatementIncomeKind;
  amount: string;
}

export interface StatementBulkEditInput {
  groupId: number;
  openingBalance: string;
  debitMultiplier: number;
  creditMultiplier: number;
  incomes?: StatementIncomeInput[];
}

export const statementBulkEditSchema = z.object({
  groupId: z.number().int().positive(),
  groups: z
    .array(
      z.object({
        id: z.number().int().positive(),
        bank: z.string().nullable(),
        accountSuffix: z.string().nullable(),
        period: z.string().nullable(),
        currency: z.string(),
        firstPage: z.number().int().positive(),
      }),
    )
    .nonempty(),
  originalOpening: z.string(),
  newOpening: z.string(),
  originalClosing: z.string(),
  newClosing: z.string(),
  totalDebit: z.string(),
  totalCredit: z.string(),
  rows: z.array(
    z.object({
      id: z.number(),
      page: z.number(),
      date: z.string(),
      description: z.string(),
      debit: z.string(),
      credit: z.string(),
      balance: z.string(),
      originalDebit: z.string(),
      originalCredit: z.string(),
      originalBalance: z.string(),
      canConvertToIncome: z.boolean(),
    }),
  ),
});

export type StatementBulkEditPreview = z.infer<typeof statementBulkEditSchema>;

export async function readStatementBulkEdit(
  file: File,
  password: string | null,
  input: { groupId: number } | null,
): Promise<StatementBulkEditPreview> {
  await ensureWasmInitialized();
  const bytes = new Uint8Array(await file.arrayBuffer());
  return statementBulkEditSchema.parse(
    JSON.parse(previewStatementJson(bytes, JSON.stringify(input), password ?? undefined)),
  );
}

export async function makeStatementBulkEditPdf(
  file: File,
  password: string | null,
  input: StatementBulkEditInput,
): Promise<File> {
  await ensureWasmInitialized();
  const bytes = new Uint8Array(await file.arrayBuffer());
  const pdf = exportStatementEdits(bytes, JSON.stringify(input), password ?? undefined);
  return new File([new Uint8Array(pdf)], `edited-${file.name}`, { type: 'application/pdf' });
}

export class ApiError extends Error {
  code?: string;
  constructor(message: string, code?: string) {
    super(message);
    this.name = 'ApiError';
    this.code = code;
  }
}

export interface UploadResponse {
  success: boolean;
  document?: {
    id: string;
    filename: string;
    totalPages: number;
    pages: Array<{
      pageIndex: number;
      width: number;
      height: number;
      textItems: Array<{
        id: string;
        text: string;
        x: number;
        y: number;
        width: number;
        height: number;
        fontSize: number;
        fontName: string;
        pageIndex: number;
      }>;
    }>;
  };
  error?: string;
}

export interface EditRequest {
  documentId: string;
  file?: File | null;
  edits: Array<{
    textItemId: string;
    pageIndex: number;
    originalText: string;
    newText: string;
    x: number;
    y: number;
    width: number;
    height: number;
    fontSize: number;
    fontName: string;
    shift?: number;
    isNumeric?: boolean;
  }>;
  password?: string;
}

export interface EditResponse {
  success: boolean;
  downloadUrl?: string;
  error?: string;
  code?: string;
}

function isPdfJsTextItem(item: PdfJsTextItem | TextMarkedContent): item is PdfJsTextItem {
  return 'str' in item && item.str.trim().length > 0;
}

function mapPdfTextItem(
  docId: string,
  pageIndex: number,
  index: number,
  item: PdfJsTextItem,
  viewportTransform: number[],
) {
  const transform = item.transform ?? [1, 0, 0, 1, 0, 0];
  const tx = transform[4] ?? 0;
  const ty = transform[5] ?? 0;

  const x =
    tx * (viewportTransform[0] ?? 1) +
    ty * (viewportTransform[2] ?? 0) +
    (viewportTransform[4] ?? 0);
  const y =
    tx * (viewportTransform[1] ?? 0) +
    ty * (viewportTransform[3] ?? 1) +
    (viewportTransform[5] ?? 0);
  const fallbackSize = Math.abs(transform[0] ?? 12) || 12;

  return {
    id: `${docId}-p${pageIndex}-t${index}`,
    text: item.str,
    x,
    y,
    width: typeof item.width === 'number' ? item.width : 100,
    height: typeof item.height === 'number' && item.height > 0 ? item.height : fallbackSize,
    fontSize: fallbackSize,
    fontName: typeof item.fontName === 'string' ? item.fontName : 'Helvetica',
    pageIndex,
  };
}

/**
 * Parses PDF pages and extracts text coordinates locally in the browser using `pdfjs-dist`.
 */
export async function uploadPdf(file: File, password?: string): Promise<UploadResponse> {
  if (file.size > MAX_PDF_FILE_SIZE) {
    throw new ApiError('File size exceeds 50MB limit');
  }

  const docId = crypto.randomUUID();
  const arrayBuffer = await file.arrayBuffer();
  const uint8Array = new Uint8Array(arrayBuffer);

  let pdfDoc: pdfjsLib.PDFDocumentProxy;
  try {
    const loadingTask = pdfjsLib.getDocument({
      data: uint8Array,
      password: password || undefined,
    });
    pdfDoc = await loadingTask.promise;
  } catch (error: unknown) {
    const err = error as { name?: string; code?: number; message?: string };
    if (err?.name === 'PasswordException' || err?.code === 1 || err?.code === 2) {
      throw new ApiError('Password required to open this PDF', 'PASSWORD_REQUIRED');
    }
    throw new ApiError(err?.message || 'Failed to parse PDF');
  }

  const pages: NonNullable<UploadResponse['document']>['pages'] = [];

  for (let i = 0; i < pdfDoc.numPages; i++) {
    const page = await pdfDoc.getPage(i + 1);
    const viewport = page.getViewport({ scale: 1.0 });
    const textContent = await page.getTextContent();
    const m = (viewport.transform || [1, 0, 0, 1, 0, 0]) as number[];

    const textItems = textContent.items
      .filter(isPdfJsTextItem)
      .map((item, idx) => mapPdfTextItem(docId, i, idx, item, m));

    pages.push({
      pageIndex: i,
      width: viewport.width,
      height: viewport.height,
      textItems,
    });
  }

  return {
    success: true,
    document: {
      id: docId,
      filename: file.name,
      totalPages: pdfDoc.numPages,
      pages,
    },
  };
}

function resolveEditTarget(edit: EditRequest['edits'][number], doc: PdfDocument) {
  const page = doc?.pages[edit.pageIndex];
  if (!page) {
    return {
      pageIndex: edit.pageIndex,
      originalText: edit.originalText,
      newText: edit.newText,
      isNumeric: edit.isNumeric,
      matchIndex: undefined as number | undefined,
    };
  }

  const originalText =
    edit.originalText ||
    page.textItems.find((t) => t.id === edit.textItemId)?.originalText ||
    page.textItems.find((t) => t.id === edit.textItemId)?.text ||
    '';

  let matchIndex: number | undefined;
  const targetTrimmed = originalText.trim();
  if (targetTrimmed) {
    let count = 0;
    for (const item of page.textItems) {
      if ((item.originalText || item.text).trim() === targetTrimmed) {
        if (item.id === edit.textItemId) {
          matchIndex = count;
          break;
        }
        count++;
      }
    }
  }

  return {
    pageIndex: edit.pageIndex,
    originalText,
    newText: edit.newText,
    isNumeric: edit.isNumeric,
    matchIndex,
  };
}

/**
 * Mutates PDF content streams locally via Rust WebAssembly (`packages/rust-core`).
 */
export async function editPdf(request: EditRequest, document: PdfDocument): Promise<EditResponse> {
  const sourceFile = request.file;
  if (!sourceFile) {
    throw new Error('Source PDF file not found in memory. Please re-open the PDF.');
  }

  await ensureWasmInitialized();

  const enrichedEdits = request.edits.map((edit) => resolveEditTarget(edit, document));

  const pdfBytes = new Uint8Array(await sourceFile.arrayBuffer());
  const editedBytes = editPdfBytes(
    pdfBytes,
    JSON.stringify(enrichedEdits),
    request.password || undefined,
  );

  const outputCopy = new Uint8Array(editedBytes.byteLength);
  outputCopy.set(editedBytes);
  const blob = new Blob([outputCopy], { type: 'application/pdf' });
  const downloadUrl = URL.createObjectURL(blob);

  return {
    success: true,
    downloadUrl,
  };
}

// ============================================
// Offline Salary Slip Persistence (IndexedDB)
// ============================================

async function readAllSlips(): Promise<SavedSalarySlip[]> {
  const stored = await get<SavedSalarySlip[]>(SALARY_SLIPS_IDB_KEY);
  return Array.isArray(stored) ? stored : [];
}

async function writeAllSlips(slips: SavedSalarySlip[]): Promise<void> {
  await set(SALARY_SLIPS_IDB_KEY, slips);
}

export interface SalarySlipListResponse {
  success: boolean;
  data: SavedSalarySlip[];
  meta: {
    total: number;
    page: number;
    limit: number;
    totalPages: number;
  };
}

export async function fetchSalarySlips(
  query: ListSalarySlipsQuery = {},
): Promise<SalarySlipListResponse> {
  const all = await readAllSlips();
  const q = query.search?.trim().toLowerCase();

  const filtered = all.filter((slip) => {
    if (query.month && slip.periodMonth !== query.month) return false;
    if (query.year && slip.periodYear !== query.year) return false;
    if (q) {
      const matchesName = slip.employeeName.toLowerCase().includes(q);
      const matchesId = slip.employeeId.toLowerCase().includes(q);
      const matchesCompany = slip.companyName.toLowerCase().includes(q);
      if (!matchesName && !matchesId && !matchesCompany) return false;
    }
    return true;
  });

  filtered.sort((a, b) => b.createdAt.localeCompare(a.createdAt));

  const page = Math.max(1, Number(query.page) || 1);
  const limit = Math.min(200, Math.max(1, Number(query.limit) || 20));
  const start = (page - 1) * limit;
  const paginated = filtered.slice(start, start + limit);

  return {
    success: true,
    data: paginated,
    meta: {
      total: filtered.length,
      page,
      limit,
      totalPages: Math.max(1, Math.ceil(filtered.length / limit)),
    },
  };
}

export async function getSalarySlip(id: string): Promise<SavedSalarySlip> {
  const all = await readAllSlips();
  const found = all.find((item) => item.id === id);
  if (!found) {
    throw new ApiError('Slip gaji tidak ditemukan', 'NOT_FOUND');
  }
  return found;
}

export async function saveSalarySlip(payload: CreateSalarySlipRequest): Promise<SavedSalarySlip> {
  const { data, templateId = 'formal_standar', theme = 'default' } = payload;
  const grossSalary = data.grossSalary ?? calculateGrossSalary(data.earnings);
  const deductions =
    data.calculatedDeductions ??
    calculateAllDeductions(data.earnings, data.deductionsConfig, data.employee.ptkpStatus);
  const netSalary = data.netSalary ?? calculateNetSalary(grossSalary, deductions);
  const now = new Date().toISOString();

  const record: SavedSalarySlip = {
    id: crypto.randomUUID(),
    companyName: data.company.name,
    employeeName: data.employee.name,
    employeeId: data.employee.employeeId,
    periodMonth: data.period.month,
    periodYear: data.period.year,
    templateId,
    theme,
    grossSalary,
    netSalary,
    data: {
      ...data,
      grossSalary,
      netSalary,
      calculatedDeductions: deductions,
      generatedAt: data.generatedAt ?? now,
    },
    createdAt: now,
    updatedAt: now,
  };

  const all = await readAllSlips();
  await writeAllSlips([record, ...all]);
  return record;
}

export async function updateSalarySlip(
  id: string,
  payload: UpdateSalarySlipRequest,
): Promise<SavedSalarySlip> {
  const all = await readAllSlips();
  const idx = all.findIndex((item) => item.id === id);
  const existing = idx >= 0 ? all[idx] : undefined;
  if (!existing) {
    throw new ApiError('Slip gaji tidak ditemukan', 'NOT_FOUND');
  }
  const nextData = payload.data ?? existing.data;
  const grossSalary = calculateGrossSalary(nextData.earnings);
  const deductions = calculateAllDeductions(
    nextData.earnings,
    nextData.deductionsConfig,
    nextData.employee.ptkpStatus,
  );
  const netSalary = calculateNetSalary(grossSalary, deductions);
  const now = new Date().toISOString();

  const updated: SavedSalarySlip = {
    ...existing,
    companyName: nextData.company.name,
    employeeName: nextData.employee.name,
    employeeId: nextData.employee.employeeId,
    periodMonth: nextData.period.month,
    periodYear: nextData.period.year,
    templateId: payload.templateId ?? existing.templateId,
    theme: payload.theme ?? existing.theme,
    grossSalary,
    netSalary,
    data: {
      ...nextData,
      grossSalary,
      netSalary,
      calculatedDeductions: deductions,
      generatedAt: now,
    },
    updatedAt: now,
  };

  const copy = [...all];
  copy[idx] = updated;
  await writeAllSlips(copy);
  return updated;
}

export async function deleteSalarySlip(id: string): Promise<boolean> {
  const all = await readAllSlips();
  const filtered = all.filter((item) => item.id !== id);
  if (filtered.length === all.length) {
    throw new ApiError('Slip gaji tidak ditemukan', 'NOT_FOUND');
  }
  await writeAllSlips(filtered);
  return true;
}

export async function exportSalarySlipsBackup(): Promise<string> {
  const all = await readAllSlips();
  return JSON.stringify(
    { version: 1, exportedAt: new Date().toISOString(), records: all },
    null,
    2,
  );
}

function extractBackupArray(parsed: unknown): unknown[] | null {
  if (Array.isArray(parsed)) {
    return parsed;
  }
  if (
    parsed &&
    typeof parsed === 'object' &&
    'records' in parsed &&
    Array.isArray(parsed.records)
  ) {
    return parsed.records;
  }
  return null;
}

export async function importSalarySlipsBackup(rawJson: string): Promise<number> {
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawJson);
  } catch {
    throw new ApiError('Format file JSON tidak valid');
  }

  const rawRecords = extractBackupArray(parsed);

  if (!rawRecords) {
    throw new ApiError('Struktur backup riwayat slip gaji tidak dikenali');
  }

  const validRecords: SavedSalarySlip[] = [];
  for (const item of rawRecords) {
    const check = SavedSalarySlipSchema.safeParse(item);
    if (check.success) {
      validRecords.push(check.data);
    }
  }

  const existing = await readAllSlips();
  const byId = new Map<string, SavedSalarySlip>(existing.map((s) => [s.id, s]));
  for (const rec of validRecords) {
    byId.set(rec.id, rec);
  }

  const merged = Array.from(byId.values()).sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  await writeAllSlips(merged);
  return validRecords.length;
}
