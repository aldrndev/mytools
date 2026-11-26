import type { FastifyInstance } from 'fastify';
import {
  calculateDeductions,
  deleteSalarySlipHandler,
  generateSalarySlip,
  getSalarySlipHandler,
  listSalarySlipsHandler,
  listTemplates,
  previewSalarySlip,
  saveSalarySlipHandler,
  updateSalarySlipHandler,
} from './controller.js';

export async function salarySlipRoutes(fastify: FastifyInstance) {
  // Generate salary slip and save as HTML file
  fastify.post('/generate', generateSalarySlip);

  // Preview salary slip (returns HTML directly)
  fastify.post('/preview', previewSalarySlip);

  // Calculate deductions only (no PDF generation)
  fastify.post('/calculate', calculateDeductions);

  // List available templates
  fastify.get('/templates', listTemplates);

  // Database persistence routes
  fastify.get('/records', listSalarySlipsHandler);
  fastify.post('/records', saveSalarySlipHandler);
  fastify.get('/records/:id', getSalarySlipHandler);
  fastify.put('/records/:id', updateSalarySlipHandler);
  fastify.delete('/records/:id', deleteSalarySlipHandler);
}
