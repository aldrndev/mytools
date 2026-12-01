/* tslint:disable */
/* eslint-disable */

/**
 * Calculate gross salary, Indonesian PPh 21 TER + BPJS deductions, and net salary.
 */
export function calculatePayrollJson(input_json: string): string;

/**
 * Edit a PDF buffer in-memory by mutating raw PDF content streams (`Tj`, `TJ`, `Td`, `Tm`)
 * while preserving embedded fonts, vector graphics, and right-aligned numeric anchors.
 */
export function editPdfBytes(pdf_bytes: Uint8Array | number[], edits_json: string, password?: string | null): Uint8Array;

export function editTaxPdf(bytes: Uint8Array | number[], input: string): Uint8Array;

export function exportStatementEdits(bytes: Uint8Array | number[], options: string, password?: string | null): Uint8Array;

/**
 * Extract editable PDF text items and viewport coordinates directly via `lopdf`.
 */
export function extractPdfDocumentJson(pdf_bytes: Uint8Array | number[], password?: string | null): string;

export function inspectTaxPdf(bytes: Uint8Array | number[], kind: string): string;

export function previewStatementJson(bytes: Uint8Array | number[], options: string, password?: string | null): string;

export type InitInput = RequestInfo | URL | Response | BufferSource | WebAssembly.Module;

export interface InitOutput {
    readonly memory: WebAssembly.Memory;
    readonly calculatePayrollJson: (a: number, b: number) => [number, number, number, number];
    readonly editPdfBytes: (a: number, b: number, c: number, d: number, e: number, f: number) => [number, number, number, number];
    readonly editTaxPdf: (a: number, b: number, c: number, d: number) => [number, number, number, number];
    readonly exportStatementEdits: (a: number, b: number, c: number, d: number, e: number, f: number) => [number, number, number, number];
    readonly extractPdfDocumentJson: (a: number, b: number, c: number, d: number) => [number, number, number, number];
    readonly inspectTaxPdf: (a: number, b: number, c: number, d: number) => [number, number, number, number];
    readonly previewStatementJson: (a: number, b: number, c: number, d: number, e: number, f: number) => [number, number, number, number];
    readonly __wbindgen_exn_store: (a: number) => void;
    readonly __externref_table_alloc: () => number;
    readonly __wbindgen_externrefs: WebAssembly.Table;
    readonly __wbindgen_malloc: (a: number, b: number) => number;
    readonly __wbindgen_realloc: (a: number, b: number, c: number, d: number) => number;
    readonly __wbindgen_free: (a: number, b: number, c: number) => void;
    readonly __externref_table_dealloc: (a: number) => void;
    readonly __wbindgen_start: () => void;
}

export type SyncInitInput = BufferSource | WebAssembly.Module;

/**
 * Instantiates the given `module`, which can either be bytes or
 * a precompiled `WebAssembly.Module`.
 *
 * @param {{ module: SyncInitInput }} module - Passing `SyncInitInput` directly is deprecated.
 *
 * @returns {InitOutput}
 */
export function initSync(module: { module: SyncInitInput } | SyncInitInput): InitOutput;

/**
 * If `module_or_path` is {RequestInfo} or {URL}, makes a request and
 * for everything else, calls `WebAssembly.instantiate` directly.
 *
 * @param {{ module_or_path: InitInput | Promise<InitInput> }} module_or_path - Passing `InitInput` directly is deprecated.
 *
 * @returns {Promise<InitOutput>}
 */
export default function __wbg_init (module_or_path?: { module_or_path: InitInput | Promise<InitInput> } | InitInput | Promise<InitInput>): Promise<InitOutput>;
