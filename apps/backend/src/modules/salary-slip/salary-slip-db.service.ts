import { type Prisma, prisma } from '@pdf-editor/database';
import type {
  CreateSalarySlipRequest,
  ListSalarySlipsQuery,
  SalarySlipData,
  UpdateSalarySlipRequest,
} from '@pdf-editor/shared';
import {
  calculateAllDeductions,
  calculateGrossSalary,
  calculateNetSalary,
} from '@pdf-editor/shared';

export async function createSalarySlipRecord(payload: CreateSalarySlipRequest) {
  const { data, templateId = 'formal_standar', theme = 'default' } = payload;

  const grossSalary = data.grossSalary ?? calculateGrossSalary(data.earnings);
  const deductions =
    data.calculatedDeductions ??
    calculateAllDeductions(data.earnings, data.deductionsConfig, data.employee.ptkpStatus);
  const netSalary = data.netSalary ?? calculateNetSalary(grossSalary, deductions);

  const fullData: SalarySlipData = {
    ...data,
    grossSalary,
    netSalary,
    calculatedDeductions: deductions,
    generatedAt: data.generatedAt ?? new Date().toISOString(),
  };

  const record = await prisma.salarySlip.create({
    data: {
      companyName: data.company.name,
      employeeName: data.employee.name,
      employeeId: data.employee.employeeId,
      periodMonth: data.period.month,
      periodYear: data.period.year,
      templateId,
      theme,
      grossSalary,
      netSalary,
      data: fullData as unknown as Prisma.InputJsonValue,
    },
  });

  return {
    ...record,
    createdAt: record.createdAt.toISOString(),
    updatedAt: record.updatedAt.toISOString(),
  };
}

export async function listSalarySlipRecords(query: ListSalarySlipsQuery) {
  const page = Math.max(1, Number(query.page) || 1);
  const limit = Math.min(100, Math.max(1, Number(query.limit) || 20));
  const skip = (page - 1) * limit;

  const where: Prisma.SalarySlipWhereInput = {};

  if (query.search) {
    where.OR = [
      { employeeName: { contains: query.search, mode: 'insensitive' } },
      { employeeId: { contains: query.search, mode: 'insensitive' } },
      { companyName: { contains: query.search, mode: 'insensitive' } },
    ];
  }

  if (query.month) {
    where.periodMonth = query.month;
  }

  if (query.year) {
    where.periodYear = query.year;
  }

  const [total, records] = await Promise.all([
    prisma.salarySlip.count({ where }),
    prisma.salarySlip.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      skip,
      take: limit,
    }),
  ]);

  return {
    data: records.map((r) => ({
      ...r,
      createdAt: r.createdAt.toISOString(),
      updatedAt: r.updatedAt.toISOString(),
    })),
    meta: {
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    },
  };
}

export async function getSalarySlipRecordById(id: string) {
  const record = await prisma.salarySlip.findUnique({
    where: { id },
  });

  if (!record) {
    return null;
  }

  return {
    ...record,
    createdAt: record.createdAt.toISOString(),
    updatedAt: record.updatedAt.toISOString(),
  };
}

export async function updateSalarySlipRecord(id: string, payload: UpdateSalarySlipRequest) {
  const existing = await prisma.salarySlip.findUnique({ where: { id } });
  if (!existing) {
    return null;
  }

  const updatedData: SalarySlipData = payload.data
    ? (payload.data as SalarySlipData)
    : (existing.data as unknown as SalarySlipData);

  const grossSalary = updatedData.grossSalary ?? calculateGrossSalary(updatedData.earnings);
  const deductions =
    updatedData.calculatedDeductions ??
    calculateAllDeductions(
      updatedData.earnings,
      updatedData.deductionsConfig,
      updatedData.employee.ptkpStatus,
    );
  const netSalary = updatedData.netSalary ?? calculateNetSalary(grossSalary, deductions);

  const fullData: SalarySlipData = {
    ...updatedData,
    grossSalary,
    netSalary,
    calculatedDeductions: deductions,
    generatedAt: new Date().toISOString(),
  };

  const record = await prisma.salarySlip.update({
    where: { id },
    data: {
      companyName: updatedData.company.name,
      employeeName: updatedData.employee.name,
      employeeId: updatedData.employee.employeeId,
      periodMonth: updatedData.period.month,
      periodYear: updatedData.period.year,
      templateId: payload.templateId ?? existing.templateId,
      theme: payload.theme ?? existing.theme,
      grossSalary,
      netSalary,
      data: fullData as unknown as Prisma.InputJsonValue,
    },
  });

  return {
    ...record,
    createdAt: record.createdAt.toISOString(),
    updatedAt: record.updatedAt.toISOString(),
  };
}

export async function deleteSalarySlipRecord(id: string) {
  const existing = await prisma.salarySlip.findUnique({ where: { id } });
  if (!existing) {
    return false;
  }

  await prisma.salarySlip.delete({ where: { id } });
  return true;
}
