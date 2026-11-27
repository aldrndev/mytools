// PDF Text Item - represents a single text element in the PDF
export interface PdfTextItem {
  id: string;
  text: string;
  x: number;
  y: number;
  width: number;
  height: number;
  fontSize: number;
  fontName: string;
  pageIndex: number;
  transform: number[];
}

// PDF Page - represents a single page
export interface PdfPage {
  pageIndex: number;
  width: number;
  height: number;
  textItems: PdfTextItem[];
}

// PDF Document - full document structure
export interface PdfDocument {
  id: string;
  filename: string;
  totalPages: number;
  pages: PdfPage[];
  uploadedAt: string;
}

// Edit Operation - a single text change
export interface EditOperation {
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
  matchIndex?: number;
}

// API Request/Response types
export interface UploadPdfResponse {
  success: boolean;
  document: PdfDocument;
  message?: string;
}

export interface EditPdfRequest {
  documentId: string;
  edits: EditOperation[];
}

export interface EditPdfResponse {
  success: boolean;
  downloadUrl: string;
  message?: string;
}

export interface ApiError {
  success: false;
  error: string;
  code?: string;
}

// Payroll/Salary Slip exports
export {
  type CalculatedDeductions,
  CalculatedDeductionsSchema,
  type CompanyInfo,
  CompanyInfoSchema,
  type CreateSalarySlipRequest,
  CreateSalarySlipRequestSchema,
  type DeductionsConfig,
  DeductionsConfigSchema,
  type Earnings,
  EarningsSchema,
  type EmployeeInfo,
  EmployeeInfoSchema,
  type GenerateSalarySlipRequest,
  GenerateSalarySlipRequestSchema,
  type JKKRiskLevel,
  JKKRiskLevelSchema,
  type ListSalarySlipsQuery,
  ListSalarySlipsQuerySchema,
  type Orientation,
  OrientationSchema,
  type PayrollPeriod,
  PayrollPeriodSchema,
  // Types
  type PTKPStatus,
  // Schemas
  PTKPStatusSchema,
  type SalarySlipData,
  SalarySlipDataSchema,
  type SavedSalarySlip,
  SavedSalarySlipSchema,
  type SlipTheme,
  SlipThemeSchema,
  type TERCategory,
  TERCategorySchema,
  type TemplateId,
  TemplateIdSchema,
  type UpdateSalarySlipRequest,
  UpdateSalarySlipRequestSchema,
} from './payroll.schema';

export {
  BPJS_KESEHATAN,
  BPJS_KETENAGAKERJAAN,
  calculateAllDeductions,
  calculateBPJSJHT,
  calculateBPJSJKK,
  calculateBPJSJKM,
  calculateBPJSJP,
  calculateBPJSKesehatan,
  calculateGrossSalary,
  calculateNetSalary,
  calculatePPh21TER,
  formatNumber,
  formatRupiah,
  // Functions
  getTERCategory,
  // Constants
  PTKP_ANNUAL,
  PTKP_TO_TER_CATEGORY,
  TER_MONTHLY_RATES,
} from './payroll-calculator';

export {
  calculateSalarySlip,
  formatPayrollPeriod,
  generateSalarySlipHTML,
  INDONESIAN_MONTH_NAMES,
  SALARY_SLIP_TEMPLATES,
  type SalarySlipResult,
} from './salary-slip-templates';
