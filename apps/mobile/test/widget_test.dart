import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mytools_mobile/main.dart';
import 'package:mytools_mobile/models/payroll_models.dart';
import 'package:mytools_mobile/services/rust_core_bridge.dart';
import 'package:mytools_mobile/services/salary_slip_db.dart';
import 'package:mytools_mobile/services/salary_slip_pdf_builder.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    final inMemoryDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: SalarySlipRepository.configureSchema,
      ),
    );
    SalarySlipRepository.instance.useDatabaseForTesting(inMemoryDb);
  });

  test('Rust FFI payroll calculation matches PPh 21 TER & BPJS spec', () {
    final result = RustCoreBridge.instance.calculatePayrollSync(
      earnings: const Earnings(basicSalary: 15000000),
      deductionsConfig: const DeductionsConfig(),
      ptkpStatus: PtkpStatus.k1,
    );

    expect(result.grossSalary, 15000000);
    expect(result.deductions.pph21, 675000);
    expect(result.deductions.bpjsKesehatanEmployee, 120000);
    expect(result.deductions.bpjsJhtEmployee, 300000);
    expect(result.deductions.bpjsJpEmployee, 105474);
    expect(
      result.netSalary,
      15000000 - result.deductions.totalEmployeeDeductions,
    );
  });

  test('Vector PDF builder + Rust FFI extract & content-stream edit roundtrip', () async {
    final calc = RustCoreBridge.instance.calculatePayrollSync(
      earnings: const Earnings(basicSalary: 12000000, transportAllowance: 1000000),
      deductionsConfig: const DeductionsConfig(),
      ptkpStatus: PtkpStatus.tk0,
    );

    final slipData = SalarySlipData(
      company: const CompanyInfo(
        name: 'PT Bank Digital Nusantara',
        address: 'Jakarta Selatan',
      ),
      employee: const EmployeeInfo(
        name: 'Budi Santoso',
        employeeId: 'EMP-2026',
        position: 'Senior Engineer',
        department: 'Engineering',
        ptkpStatus: PtkpStatus.tk0,
      ),
      period: const PayrollPeriod(month: 11, year: 2026),
      earnings: const Earnings(basicSalary: 12000000, transportAllowance: 1000000),
      deductionsConfig: const DeductionsConfig(),
      calculatedDeductions: calc.deductions,
      grossSalary: calc.grossSalary,
      netSalary: calc.netSalary,
      generatedAt: '2026-11-26T00:00:00Z',
    );

    final pdfBytes = await SalarySlipPdfBuilder.buildPdf(
      data: slipData,
      templateId: SlipTemplateId.formalStandar,
    );
    expect(pdfBytes.length, greaterThan(1000));

    final extracted = RustCoreBridge.instance.extractDocumentSync(pdfBytes);
    expect(extracted.totalPages, 1);
    expect(extracted.pages.first.textItems, isNotEmpty);

    // Find a text item to edit via Rust content-stream mutation
    final targetItem = extracted.pages.first.textItems.firstWhere(
      (item) => item.originalText.contains('EMP-2026'),
    );
    targetItem.text = targetItem.originalText.replaceAll('EMP-2026', 'EMP-9999');

    final editedPdfBytes = RustCoreBridge.instance.editPdfBytesSync(
      pdfBytes,
      editsJsonList: [targetItem.toEditOperationJson()],
    );

    final reExtracted = RustCoreBridge.instance.extractDocumentSync(editedPdfBytes);
    final texts = reExtracted.pages.first.textItems.map((e) => e.originalText).toList();
    expect(texts.any((t) => t.contains('EMP-9999')), isTrue);
    expect(texts.any((t) => t.contains('EMP-2026')), isFalse);
  });

  test('SQLite repository CRUD & cross-platform JSON backup/restore', () async {
    final calc = RustCoreBridge.instance.calculatePayrollSync(
      earnings: const Earnings(basicSalary: 10000000),
      deductionsConfig: const DeductionsConfig(),
      ptkpStatus: PtkpStatus.tk0,
    );

    final saved = await SalarySlipRepository.instance.saveOrUpdateSlip(
      data: SalarySlipData(
        company: const CompanyInfo(name: 'PT Maju Bersama'),
        employee: const EmployeeInfo(name: 'Siti Aminah', employeeId: 'NIK-01'),
        period: const PayrollPeriod(month: 10, year: 2026),
        earnings: const Earnings(basicSalary: 10000000),
        deductionsConfig: const DeductionsConfig(),
        calculatedDeductions: calc.deductions,
        grossSalary: calc.grossSalary,
        netSalary: calc.netSalary,
        generatedAt: '2026-10-25T00:00:00Z',
      ),
      templateId: SlipTemplateId.formalCorporate,
    );

    final all = await SalarySlipRepository.instance.listSlips(search: 'Siti');
    expect(all.length, 1);
    expect(all.first.id, saved.id);

    final backupJson = await SalarySlipRepository.instance.exportBackupJson();
    await SalarySlipRepository.instance.deleteSlip(saved.id);
    expect(await SalarySlipRepository.instance.listSlips(), isEmpty);

    final imported = await SalarySlipRepository.instance.importBackupJson(backupJson);
    expect(imported, 1);
    expect((await SalarySlipRepository.instance.listSlips()).length, 1);
  });

  testWidgets('Bottom navigation switches between PDF Editor, Slip Gaji, and Riwayat', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const MyToolsApp());
    });
    await tester.pump();

    expect(find.text('Bank Statement Editor'), findsOneWidget);

    await tester.tap(find.text('Slip Gaji'));
    await tester.pump();
    expect(find.text('Identitas Perusahaan'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Riwayat'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('Riwayat Slip Gaji'), findsOneWidget);
  });
}
