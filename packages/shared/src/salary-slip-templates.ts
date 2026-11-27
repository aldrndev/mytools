import type {
  CalculatedDeductions,
  CompanyInfo,
  DeductionsConfig,
  Earnings,
  EmployeeInfo,
  Orientation,
  PayrollPeriod,
  SlipTheme,
  TemplateId,
} from './payroll.schema';
import {
  calculateAllDeductions,
  calculateGrossSalary,
  calculateNetSalary,
  formatRupiah,
} from './payroll-calculator';

export const SALARY_SLIP_TEMPLATES = [
  {
    id: 'formal_standar' as const,
    name: 'Standar Umum',
    description: 'Format dua kolom standar HRD',
  },
  {
    id: 'formal_compact' as const,
    name: 'Slip Rahasia',
    description: 'Format ringkas 1 kolom',
  },
  {
    id: 'formal_corporate' as const,
    name: 'Korporat',
    description: 'Gaya perusahaan besar',
  },
];

export interface SalarySlipResult {
  grossSalary: number;
  netSalary: number;
  deductions: CalculatedDeductions;
  company: CompanyInfo;
  employee: EmployeeInfo;
  period: PayrollPeriod;
  earnings: Earnings;
  generatedAt: string;
}

export function calculateSalarySlip(
  company: CompanyInfo,
  employee: EmployeeInfo,
  period: PayrollPeriod,
  earnings: Earnings,
  deductionsConfig: DeductionsConfig,
): SalarySlipResult {
  const grossSalary = calculateGrossSalary(earnings);
  const deductions = calculateAllDeductions(earnings, deductionsConfig, employee.ptkpStatus);
  const netSalary = calculateNetSalary(grossSalary, deductions);
  return {
    grossSalary,
    netSalary,
    deductions,
    company,
    employee,
    period,
    earnings,
    generatedAt: new Date().toISOString(),
  };
}

export const INDONESIAN_MONTH_NAMES = [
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
] as const;

export function formatPayrollPeriod(period: PayrollPeriod): string {
  return `${INDONESIAN_MONTH_NAMES[period.month - 1] ?? ''} ${period.year}`;
}

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function generateSalarySlipHTML(
  result: SalarySlipResult,
  templateId: TemplateId,
  _theme: SlipTheme = 'default',
  orientation: Orientation = 'portrait',
  isPreview = false,
): string {
  const { company, employee, period, earnings, deductions, grossSalary, netSalary } = result;
  const periodText = formatPayrollPeriod(period);

  const earningsItems = [
    { label: 'Gaji Pokok', amount: earnings.basicSalary },
    { label: 'Tunjangan Jabatan', amount: earnings.positionAllowance },
    { label: 'Tunjangan Transport', amount: earnings.transportAllowance },
    { label: 'Tunjangan Makan', amount: earnings.mealAllowance },
    { label: 'Tunjangan Perumahan', amount: earnings.housingAllowance },
    { label: 'Tunjangan Komunikasi', amount: earnings.communicationAllowance },
    { label: 'Lembur', amount: earnings.overtime },
    { label: 'Bonus', amount: earnings.bonus },
    { label: 'THR', amount: earnings.thr },
    ...earnings.otherEarnings.map((e) => ({ label: escapeHtml(e.name), amount: e.amount })),
  ].filter((e) => e.amount > 0);

  const deductionItems = [
    { label: 'PPh 21', amount: deductions.pph21 },
    { label: 'BPJS Kesehatan', amount: deductions.bpjsKesehatanEmployee },
    { label: 'BPJS JHT (2%)', amount: deductions.bpjsJhtEmployee },
    { label: 'BPJS JP (1%)', amount: deductions.bpjsJpEmployee },
    ...deductions.customDeductions.map((d) => ({
      label: escapeHtml(d.name),
      amount: d.amount,
    })),
  ].filter((d) => d.amount > 0);

  const totalDed = deductionItems.reduce((a, b) => a + b.amount, 0);
  const printScript = isPreview
    ? ''
    : '<script>window.onload=function(){setTimeout(function(){window.print();},400);};</script>';

  const data: TemplateData = {
    company,
    employee,
    periodText,
    earningsItems,
    deductionItems,
    grossSalary,
    netSalary,
    totalDed,
    orientation,
    printScript,
  };

  switch (templateId) {
    case 'formal_compact':
      return renderVariant(data, 'compact');
    case 'formal_corporate':
      return renderVariant(data, 'corporate');
    default:
      return renderVariant(data, 'standar');
  }
}

interface TemplateData {
  company: CompanyInfo;
  employee: EmployeeInfo;
  periodText: string;
  earningsItems: Array<{ label: string; amount: number }>;
  deductionItems: Array<{ label: string; amount: number }>;
  grossSalary: number;
  netSalary: number;
  totalDed: number;
  orientation: Orientation;
  printScript: string;
}

function getBaseCSS(orientation: Orientation): string {
  const width = orientation === 'landscape' ? '297mm' : '210mm';
  const height = orientation === 'landscape' ? '210mm' : '297mm';

  return `
    @page { size: A4 ${orientation}; margin: 0; }
    * { margin: 0; padding: 0; box-sizing: border-box; }
    html, body {
      width: 100%;
      height: 100%;
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    body {
      font-family: Arial, Helvetica, sans-serif;
      font-size: 11px;
      line-height: 1.35;
      color: #111;
      background: #fff;
    }
    .container {
      width: 100%;
      display: flex;
      flex-direction: column;
      padding: 15mm;
      min-height: 100vh;
      margin: 0 auto;
    }
    @media screen {
      .container {
        max-width: ${orientation === 'landscape' ? '1000px' : '800px'};
        border: 1px solid #ccc;
        margin: 20px auto;
        box-shadow: 0 4px 12px rgba(0,0,0,0.15);
      }
    }
    @media print {
      body { width: ${width}; height: ${height}; }
      .container {
        width: ${width};
        height: auto;
        min-height: 0;
        padding: 15mm 20mm;
        box-shadow: none;
        margin: 0;
        border: none;
      }
    }
    table { width: 100%; border-collapse: collapse; }
    th, td { padding: 5px 8px; text-align: left; vertical-align: top; }
    .text-right { text-align: right; }
    .text-center { text-align: center; }
    .font-bold { font-weight: 600; }
  `;
}

function companySection(c: CompanyInfo): string {
  const logo = c.logoBase64 || c.logoUrl;
  const safeLogo =
    logo &&
    (logo.startsWith('data:image/') || logo.startsWith('https://') || logo.startsWith('http://'))
      ? `<img src="${escapeHtml(logo)}" alt="" style="height:48px;max-width:200px;object-fit:contain;margin-bottom:6px;">`
      : '';
  const addressHtml = c.address
    ? `<div style="font-size:10px;color:#555;margin-top:2px;">${escapeHtml(c.address)}</div>`
    : '';

  return `<div style="display:flex;flex-direction:column;align-items:flex-start;">
    ${safeLogo}
    <div style="font-size:14px;font-weight:700;color:#000;margin-top:2px;">${escapeHtml(c.name)}</div>
    ${addressHtml}
  </div>`;
}

function employeeTable(e: EmployeeInfo): string {
  const leftItems: [string, string][] = [
    ['NIK', escapeHtml(e.employeeId)],
    ['Nama', escapeHtml(e.name)],
  ];

  const rightItems: [string, string][] = [];
  if (e.position) rightItems.push(['Posisi', escapeHtml(e.position)]);
  if (e.department) rightItems.push(['Departemen', escapeHtml(e.department)]);
  if (e.bankName && e.bankAccount) {
    rightItems.push(['Rekening', `${escapeHtml(e.bankName)} - ${escapeHtml(e.bankAccount)}`]);
  }

  const maxRows = Math.max(leftItems.length, rightItems.length);
  const rows: string[] = [];

  for (let i = 0; i < maxRows; i++) {
    const left = leftItems[i];
    const right = rightItems[i];

    const leftTd = left
      ? `<td style="width:70px;color:#333;font-size:11px;padding:4px 0;">${left[0]}</td><td style="width:12px;color:#333;font-size:11px;">:</td><td style="font-size:11px;font-weight:700;padding:4px 0;color:#000;">${left[1]}</td>`
      : '<td style="width:70px;"></td><td style="width:12px;"></td><td></td>';

    const rightTd = right
      ? `<td style="width:85px;color:#333;font-size:11px;padding:4px 0;padding-left:32px;">${right[0]}</td><td style="width:12px;color:#333;font-size:11px;">:</td><td style="font-size:11px;font-weight:700;padding:4px 0;color:#000;">${right[1]}</td>`
      : '<td style="width:85px;"></td><td style="width:12px;"></td><td></td>';

    rows.push(`<tr>${leftTd}${rightTd}</tr>`);
  }

  return `<table style="width:100%;margin-top:8px;margin-bottom:16px;border-collapse:collapse;border-top:1.5px solid #333;border-bottom:1.5px solid #333;padding:6px 0;"><tbody>${rows.join('')}</tbody></table>`;
}

function employeeInline(e: EmployeeInfo): string {
  const parts = [`NIK: ${escapeHtml(e.employeeId)}`, `Nama: ${escapeHtml(e.name)}`];
  if (e.position) parts.push(`Posisi: ${escapeHtml(e.position)}`);
  if (e.department) parts.push(`Departemen: ${escapeHtml(e.department)}`);
  return parts.join(' | ');
}

function dataTable(
  title: string,
  items: Array<{ label: string; amount: number }>,
  total: number,
  totalLabel: string,
): string {
  const rows = items
    .map(
      (i) =>
        `<tr><td style="padding:5px 0;font-size:11px;color:#222;">${i.label}</td><td class="text-right" style="padding:5px 0;font-size:11px;font-weight:600;color:#222;">${formatRupiah(i.amount)}</td></tr>`,
    )
    .join('');
  return `<div style="width:100%;">
    <div style="padding:6px 0;font-weight:700;font-size:12px;border-top:1.5px solid #222;border-bottom:1px solid #ddd;text-transform:uppercase;color:#000;">${title}</div>
    <table style="width:100%;border-collapse:collapse;margin-top:4px;margin-bottom:6px;">
      <tbody>${rows}</tbody>
    </table>
    <div style="display:flex;justify-content:space-between;align-items:center;padding:7px 0;font-weight:700;font-size:11.5px;border-top:1.5px solid #222;border-bottom:1.5px solid #222;color:#000;">
      <span>${totalLabel}</span>
      <span>${formatRupiah(total)}</span>
    </div>
  </div>`;
}

function netPayBox(amount: number): string {
  return `<div style="border-top:2px solid #222;border-bottom:2px solid #222;padding:12px 0;display:flex;justify-content:space-between;align-items:center;margin-top:20px;">
    <span style="font-weight:700;font-size:13px;color:#000;">Take Home Pay</span>
    <span style="font-size:20px;font-weight:800;color:#000;">${formatRupiah(amount)}</span>
  </div>`;
}

function footer(): string {
  return `<div style="margin-top:28px;padding-top:8px;font-size:10px;color:#555;font-style:italic;">This e-slip does not require a signature</div>`;
}

function renderVariant(d: TemplateData, variant: 'standar' | 'compact' | 'corporate'): string {
  const {
    company,
    employee,
    periodText,
    earningsItems,
    deductionItems,
    grossSalary,
    netSalary,
    totalDed,
    orientation,
    printScript,
  } = d;
  const css = getBaseCSS(orientation);
  const isLandscape = orientation === 'landscape';
  const safeEmpName = escapeHtml(employee.name);

  switch (variant) {
    case 'compact':
      return `<!DOCTYPE html><html lang="id"><head><meta charset="UTF-8"><title>Slip Gaji - ${safeEmpName}</title><style>${css}
        body { font-size: 9px; }
        .header { display: flex; justify-content: space-between; border-bottom: 1px solid #999; padding-bottom: 8px; margin-bottom: 12px; }
      </style>${printScript}</head><body><div class="container">
        <div class="header">
          ${companySection(company)}
          <div style="font-size:9px;color:#555;text-align:right;">${periodText}</div>
        </div>
        <div style="font-size:9px;color:#555;margin-bottom:12px;">${employeeInline(employee)}</div>
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:14px;margin-bottom:12px;">
          <div><div style="font-weight:600;margin-bottom:6px;font-size:10px;">Pendapatan</div>${earningsItems
            .map(
              (e) =>
                `<div style="display:flex;justify-content:space-between;padding:3px 0;border-bottom:1px dotted #ddd;"><span>${e.label}</span><span>${formatRupiah(e.amount)}</span></div>`,
            )
            .join(
              '',
            )}<div style="display:flex;justify-content:space-between;padding:6px 0;font-weight:600;border-top:1px solid #999;margin-top:6px;"><span>Total</span><span>${formatRupiah(grossSalary)}</span></div></div>
          <div><div style="font-weight:600;margin-bottom:6px;font-size:10px;">Potongan</div>${deductionItems
            .map(
              (item) =>
                `<div style="display:flex;justify-content:space-between;padding:3px 0;border-bottom:1px dotted #ddd;"><span>${item.label}</span><span>${formatRupiah(item.amount)}</span></div>`,
            )
            .join(
              '',
            )}<div style="display:flex;justify-content:space-between;padding:6px 0;font-weight:600;border-top:1px solid #999;margin-top:6px;"><span>Total</span><span>${formatRupiah(totalDed)}</span></div></div>
        </div>
        <div style="border-top:2px dashed #999;border-bottom:2px dashed #999;padding:10px 14px;display:flex;justify-content:space-between;font-weight:600;margin-top:8px;"><span>GAJI BERSIH</span><span style="font-size:14px;">${formatRupiah(netSalary)}</span></div>
      </div></body></html>`;

    case 'corporate':
      return `<!DOCTYPE html><html lang="id"><head><meta charset="UTF-8"><title>Slip Gaji - ${safeEmpName}</title><style>${css}
        .header-bar { border-top: 2px solid #333; border-bottom: 2px solid #333; padding: 10px 15px; display: flex; justify-content: space-between; align-items: center; margin-top: 10px; margin-bottom: 20px; }
      </style>${printScript}</head><body><div class="container">
        <div style="margin-bottom:5px;">${companySection(company)}</div>
        <div class="header-bar">
          <div style="font-size:11px;font-weight:600;letter-spacing:0.5px;text-transform:uppercase;">SLIP GAJI KARYAWAN</div>
          <div style="font-size:11px;">${periodText}</div>
        </div>
        <div>
          ${employeeTable(employee)}
          <div style="display:grid;grid-template-columns:${isLandscape ? '1fr 1fr' : '1fr'};gap:16px;margin-bottom:16px;">
            ${dataTable('PENDAPATAN', earningsItems, grossSalary, 'Total')}
            ${dataTable('POTONGAN', deductionItems, totalDed, 'Total')}
          </div>
          ${netPayBox(netSalary)}
          ${footer()}
        </div>
      </div></body></html>`;

    default:
      return `<!DOCTYPE html><html lang="id"><head><meta charset="UTF-8"><title>Slip Gaji - ${safeEmpName}</title><style>${css}
        .header { display: flex; justify-content: space-between; align-items: flex-start; border-bottom: 2px solid #333; padding-bottom: 12px; margin-bottom: 14px; }
      </style>${printScript}</head><body><div class="container">
        <div class="header">
          ${companySection(company)}
          <div style="text-align:right;">
            <div style="font-size:14px;font-weight:700;letter-spacing:0.3px;color:#000;">Rincian Pembayaran Penghasilan Pegawai</div>
            <div style="font-size:12px;font-weight:500;color:#333;margin-top:2px;">${periodText}</div>
            <div style="font-size:10px;font-style:italic;color:#666;margin-top:2px;">Pribadi &amp; Rahasia</div>
          </div>
        </div>
        ${employeeTable(employee)}
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:24px;margin-bottom:16px;">
          ${dataTable('PENDAPATAN', earningsItems, grossSalary, 'Total Pendapatan')}
          ${dataTable('POTONGAN', deductionItems, totalDed, 'Total Potongan')}
        </div>
        ${netPayBox(netSalary)}
        ${footer()}
      </div></body></html>`;
  }
}
