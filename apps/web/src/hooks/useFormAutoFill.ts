import type { CompanyInfo, DeductionsConfig } from '@pdf-editor/shared';
import { useState } from 'react';

const STORAGE_KEYS = {
  COMPANY_INFO: 'salary_slip_auto_fill_company',
  DEDUCTIONS_CONFIG: 'salary_slip_auto_fill_deductions',
} as const;

const DEFAULT_COMPANY_INFO: CompanyInfo = {
  name: '',
  address: '',
  logoUrl: '',
  logoBase64: '',
};

const DEFAULT_DEDUCTIONS_CONFIG: DeductionsConfig = {
  jkkRiskLevel: 'LOW',
  includeBpjsKesehatan: true,
  includeBpjsKetenagakerjaan: true,
  customDeductions: [],
};

export function useFormAutoFill() {
  const [savedCompany, setSavedCompany] = useState<CompanyInfo>(() => {
    try {
      const stored = localStorage.getItem(STORAGE_KEYS.COMPANY_INFO);
      return stored ? JSON.parse(stored) : DEFAULT_COMPANY_INFO;
    } catch {
      return DEFAULT_COMPANY_INFO;
    }
  });

  const [savedDeductions, setSavedDeductions] = useState<DeductionsConfig>(() => {
    try {
      const stored = localStorage.getItem(STORAGE_KEYS.DEDUCTIONS_CONFIG);
      return stored ? JSON.parse(stored) : DEFAULT_DEDUCTIONS_CONFIG;
    } catch {
      return DEFAULT_DEDUCTIONS_CONFIG;
    }
  });

  const saveCompanyInfo = (company: CompanyInfo) => {
    try {
      setSavedCompany(company);
      localStorage.setItem(STORAGE_KEYS.COMPANY_INFO, JSON.stringify(company));
    } catch {
      // Ignore storage errors (quota/disabled)
    }
  };

  const saveDeductionsConfig = (config: DeductionsConfig) => {
    try {
      setSavedDeductions(config);
      localStorage.setItem(STORAGE_KEYS.DEDUCTIONS_CONFIG, JSON.stringify(config));
    } catch {
      // Ignore storage errors
    }
  };

  const clearAutoFill = () => {
    try {
      localStorage.removeItem(STORAGE_KEYS.COMPANY_INFO);
      localStorage.removeItem(STORAGE_KEYS.DEDUCTIONS_CONFIG);
      setSavedCompany(DEFAULT_COMPANY_INFO);
      setSavedDeductions(DEFAULT_DEDUCTIONS_CONFIG);
    } catch {
      // Ignore storage errors
    }
  };

  return {
    savedCompany,
    savedDeductions,
    saveCompanyInfo,
    saveDeductionsConfig,
    clearAutoFill,
  };
}
