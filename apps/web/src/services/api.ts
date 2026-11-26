export class ApiError extends Error {
  code?: string;
  constructor(message: string, code?: string) {
    super(message);
    this.name = 'ApiError';
    this.code = code;
  }
}

const API_BASE = `${import.meta.env.VITE_API_URL || ''}/api`;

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
  code?: string; // Add code for error handling
}

export async function uploadPdf(file: File, password?: string): Promise<UploadResponse> {
  const formData = new FormData();
  formData.append('file', file);

  const headers: Record<string, string> = {};
  if (password) {
    headers['x-pdf-password'] = password;
  }

  const response = await fetch(`${API_BASE}/pdf/upload`, {
    method: 'POST',
    headers,
    body: formData,
  });

  if (!response.ok) {
    const error = await response.json();
    throw new ApiError(error.error || 'Failed to upload PDF', error.code);
  }

  return response.json();
}

export async function editPdf(request: EditRequest): Promise<EditResponse> {
  const response = await fetch(`${API_BASE}/pdf/edit`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(request),
  });

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error || 'Failed to edit PDF');
  }

  return response.json();
}

export function getDownloadUrl(documentId: string): string {
  return `${API_BASE}/pdf/${documentId}/download`;
}

// ============================================
// Salary Slip Database CRUD API
// ============================================

import type {
  CreateSalarySlipRequest,
  ListSalarySlipsQuery,
  SavedSalarySlip,
  UpdateSalarySlipRequest,
} from '@pdf-editor/shared';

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
  const params = new URLSearchParams();
  if (query.search) params.append('search', query.search);
  if (query.month) params.append('month', String(query.month));
  if (query.year) params.append('year', String(query.year));
  if (query.page) params.append('page', String(query.page));
  if (query.limit) params.append('limit', String(query.limit));

  const response = await fetch(`${API_BASE}/salary-slip/records?${params.toString()}`);
  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw new ApiError(error.error || 'Gagal mengambil data riwayat slip gaji', error.code);
  }

  return response.json();
}

export async function getSalarySlip(id: string): Promise<SavedSalarySlip> {
  const response = await fetch(`${API_BASE}/salary-slip/records/${id}`);
  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw new ApiError(error.error || 'Slip gaji tidak ditemukan', error.code);
  }

  const result = await response.json();
  return result.data;
}

export async function saveSalarySlip(payload: CreateSalarySlipRequest): Promise<SavedSalarySlip> {
  const response = await fetch(`${API_BASE}/salary-slip/records`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });

  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw new ApiError(error.error || 'Gagal menyimpan slip gaji', error.code);
  }

  const result = await response.json();
  return result.data;
}

export async function updateSalarySlip(
  id: string,
  payload: UpdateSalarySlipRequest,
): Promise<SavedSalarySlip> {
  const response = await fetch(`${API_BASE}/salary-slip/records/${id}`, {
    method: 'PUT',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });

  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw new ApiError(error.error || 'Gagal memperbarui slip gaji', error.code);
  }

  const result = await response.json();
  return result.data;
}

export async function deleteSalarySlip(id: string): Promise<boolean> {
  const response = await fetch(`${API_BASE}/salary-slip/records/${id}`, {
    method: 'DELETE',
  });

  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw new ApiError(error.error || 'Gagal menghapus slip gaji', error.code);
  }

  return true;
}
