import { randomUUID } from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { type GenerateSalarySlipBody, GenerateSalarySlipBodySchema } from './schema.js';
import { calculateSalarySlip, formatPeriod, generateSalarySlipHTML, TEMPLATES } from './service.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUTPUT_DIR = path.join(__dirname, '..', '..', '..', 'output', 'salary-slips');

// Ensure output directory exists
async function ensureOutputDir() {
  try {
    await fs.mkdir(OUTPUT_DIR, { recursive: true });
  } catch {
    // Directory already exists
  }
}

export async function generateSalarySlip(
  request: FastifyRequest<{ Body: GenerateSalarySlipBody }>,
  reply: FastifyReply,
) {
  try {
    // Validate request body
    const parseResult = GenerateSalarySlipBodySchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        success: false,
        error: 'Validation failed',
        details: parseResult.error.flatten(),
      });
    }

    const {
      company,
      employee,
      period,
      earnings,
      deductionsConfig,
      templateId,
      theme,
      orientation,
    } = parseResult.data;

    // Calculate salary slip
    const result = calculateSalarySlip(company, employee, period, earnings, deductionsConfig);

    // Generate HTML
    const html = generateSalarySlipHTML(result, templateId, theme, orientation);

    // Save HTML file
    await ensureOutputDir();
    const filename = `slip-gaji-${employee.employeeId}-${period.year}-${String(
      period.month,
    ).padStart(2, '0')}-${randomUUID().slice(0, 8)}.html`;
    const filepath = path.join(OUTPUT_DIR, filename);
    await fs.writeFile(filepath, html, 'utf-8');

    // Auto-save to database asynchronously or silently
    let dbRecordId: string | null = null;
    try {
      const savedRecord = await createSalarySlipRecord({
        data: {
          company,
          employee,
          period,
          earnings,
          deductionsConfig,
          grossSalary: result.grossSalary,
          netSalary: result.netSalary,
          calculatedDeductions: result.deductions,
          generatedAt: new Date().toISOString(),
        },
        templateId,
        theme,
      });
      dbRecordId = savedRecord.id;
    } catch (dbErr) {
      request.log.warn(dbErr, 'Failed to auto-save salary slip to database');
    }

    // Return response
    return reply.send({
      success: true,
      data: {
        id: dbRecordId,
        downloadUrl: `/files/salary-slips/${filename}`,
        filename,
        grossSalary: result.grossSalary,
        netSalary: result.netSalary,
        deductions: {
          pph21: result.deductions.pph21,
          bpjsKesehatanEmployee: result.deductions.bpjsKesehatanEmployee,
          bpjsJhtEmployee: result.deductions.bpjsJhtEmployee,
          bpjsJpEmployee: result.deductions.bpjsJpEmployee,
          totalEmployeeDeductions: result.deductions.totalEmployeeDeductions,
        },
      },
    });
  } catch (error) {
    request.log.error(error, 'Failed to generate salary slip');
    return reply.status(500).send({
      success: false,
      error: 'Failed to generate salary slip',
    });
  }
}

export async function listTemplates(_request: FastifyRequest, reply: FastifyReply) {
  return reply.send({
    success: true,
    templates: TEMPLATES,
  });
}

export async function previewSalarySlip(
  request: FastifyRequest<{ Body: GenerateSalarySlipBody }>,
  reply: FastifyReply,
) {
  try {
    const parseResult = GenerateSalarySlipBodySchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        success: false,
        error: 'Validation failed',
        details: parseResult.error.flatten(),
      });
    }

    const {
      company,
      employee,
      period,
      earnings,
      deductionsConfig,
      templateId,
      theme,
      orientation,
    } = parseResult.data;

    // Calculate salary slip
    const result = calculateSalarySlip(company, employee, period, earnings, deductionsConfig);

    // Generate HTML
    const html = generateSalarySlipHTML(result, templateId, theme, orientation, true);

    // Return HTML directly for preview
    return reply.header('Content-Type', 'text/html').send(html);
  } catch (error) {
    request.log.error(error, 'Failed to generate preview');
    return reply.status(500).send({
      success: false,
      error: 'Failed to generate preview',
    });
  }
}

export async function calculateDeductions(
  request: FastifyRequest<{ Body: GenerateSalarySlipBody }>,
  reply: FastifyReply,
) {
  try {
    const parseResult = GenerateSalarySlipBodySchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        success: false,
        error: 'Validation failed',
        details: parseResult.error.flatten(),
      });
    }

    const { company, employee, period, earnings, deductionsConfig } = parseResult.data;

    // Calculate salary slip
    const result = calculateSalarySlip(company, employee, period, earnings, deductionsConfig);

    // Return calculation results only (no HTML generation)
    return reply.send({
      success: true,
      data: {
        grossSalary: result.grossSalary,
        netSalary: result.netSalary,
        period: formatPeriod(period),
        deductions: result.deductions,
        earnings: {
          ...earnings,
          total: result.grossSalary,
        },
      },
    });
  } catch (error) {
    request.log.error(error, 'Failed to calculate deductions');
    return reply.status(500).send({
      success: false,
      error: 'Failed to calculate deductions',
    });
  }
}

// ============================================
// Database Persistence Handlers
// ============================================

import {
  CreateSalarySlipRequestSchema,
  ListSalarySlipsQuerySchema,
  UpdateSalarySlipRequestSchema,
} from '@pdf-editor/shared';
import {
  createSalarySlipRecord,
  deleteSalarySlipRecord,
  getSalarySlipRecordById,
  listSalarySlipRecords,
  updateSalarySlipRecord,
} from './salary-slip-db.service.js';

export async function saveSalarySlipHandler(request: FastifyRequest, reply: FastifyReply) {
  try {
    const parseResult = CreateSalarySlipRequestSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        success: false,
        error: 'Validation failed',
        details: parseResult.error.flatten(),
      });
    }

    const record = await createSalarySlipRecord(parseResult.data);
    return reply.status(201).send({
      success: true,
      data: record,
    });
  } catch (error) {
    request.log.error(error, 'Failed to save salary slip');
    return reply.status(500).send({
      success: false,
      error: 'Failed to save salary slip to database',
    });
  }
}

export async function listSalarySlipsHandler(request: FastifyRequest, reply: FastifyReply) {
  try {
    const parseResult = ListSalarySlipsQuerySchema.safeParse(request.query);
    if (!parseResult.success) {
      return reply.status(400).send({
        success: false,
        error: 'Invalid query parameters',
        details: parseResult.error.flatten(),
      });
    }

    const result = await listSalarySlipRecords(parseResult.data);
    return reply.send({
      success: true,
      ...result,
    });
  } catch (error) {
    request.log.error(error, 'Failed to list salary slips');
    return reply.status(500).send({
      success: false,
      error: 'Failed to retrieve salary slip records',
    });
  }
}

export async function getSalarySlipHandler(
  request: FastifyRequest<{ Params: { id: string } }>,
  reply: FastifyReply,
) {
  try {
    const { id } = request.params;
    const record = await getSalarySlipRecordById(id);
    if (!record) {
      return reply.status(404).send({
        success: false,
        error: 'Salary slip not found',
      });
    }

    return reply.send({
      success: true,
      data: record,
    });
  } catch (error) {
    request.log.error(error, 'Failed to get salary slip');
    return reply.status(500).send({
      success: false,
      error: 'Failed to retrieve salary slip',
    });
  }
}

export async function updateSalarySlipHandler(
  request: FastifyRequest<{ Params: { id: string } }>,
  reply: FastifyReply,
) {
  try {
    const { id } = request.params;
    const parseResult = UpdateSalarySlipRequestSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        success: false,
        error: 'Validation failed',
        details: parseResult.error.flatten(),
      });
    }

    const record = await updateSalarySlipRecord(id, parseResult.data);
    if (!record) {
      return reply.status(404).send({
        success: false,
        error: 'Salary slip not found',
      });
    }

    return reply.send({
      success: true,
      data: record,
    });
  } catch (error) {
    request.log.error(error, 'Failed to update salary slip');
    return reply.status(500).send({
      success: false,
      error: 'Failed to update salary slip',
    });
  }
}

export async function deleteSalarySlipHandler(
  request: FastifyRequest<{ Params: { id: string } }>,
  reply: FastifyReply,
) {
  try {
    const { id } = request.params;
    const deleted = await deleteSalarySlipRecord(id);
    if (!deleted) {
      return reply.status(404).send({
        success: false,
        error: 'Salary slip not found',
      });
    }

    return reply.send({
      success: true,
      message: 'Salary slip deleted successfully',
    });
  } catch (error) {
    request.log.error(error, 'Failed to delete salary slip');
    return reply.status(500).send({
      success: false,
      error: 'Failed to delete salary slip',
    });
  }
}
