import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, TextField;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mytools_mobile/main.dart';
import 'package:mytools_mobile/models/payroll_models.dart';
import 'package:mytools_mobile/screens/home_screen.dart';
import 'package:mytools_mobile/screens/tax_document_screen.dart';
import 'package:mytools_mobile/services/company_logo.dart';
import 'package:mytools_mobile/services/rust_core_bridge.dart';
import 'package:mytools_mobile/services/salary_slip_db.dart';
import 'package:mytools_mobile/services/salary_slip_pdf_builder.dart';
import 'package:mytools_mobile/theme/app_theme.dart';
import 'package:mytools_mobile/widgets/studio_ui.dart';

const _testLogoBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAACAAAAAQCAYAAAB3AH1ZAAAAJElEQVR4nGOQj17xfyAxw6gDRh0w6oBRB4w6YNQBow4YaAcAACxoQj3gqc7lAAAAAElFTkSuQmCC';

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

  test(
    'Vector PDF builder + Rust FFI extract & content-stream edit roundtrip',
    () async {
      final calc = RustCoreBridge.instance.calculatePayrollSync(
        earnings: const Earnings(
          basicSalary: 12000000,
          transportAllowance: 1000000,
        ),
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
        earnings: const Earnings(
          basicSalary: 12000000,
          transportAllowance: 1000000,
        ),
        deductionsConfig: const DeductionsConfig(),
        calculatedDeductions: calc.deductions,
        grossSalary: calc.grossSalary,
        netSalary: calc.netSalary,
        generatedAt: '2026-11-26T00:00:00Z',
      );

      final logo = await CompanyLogo.encodeFile(base64Decode(_testLogoBase64));
      final imageMarker = RegExp(r'/Subtype\s*/Image\b');
      for (final template in SlipTemplateId.values) {
        for (final orientation in SlipOrientation.values) {
          final brandedSlip = SalarySlipData.fromJson({
            ...slipData.toJson(),
            'company': slipData.company.copyWith(logoBase64: logo).toJson(),
            'orientation': orientation.id,
          });
          final withLogo = await SalarySlipPdfBuilder.buildPdf(
            data: brandedSlip,
            templateId: template,
          );
          expect(
            imageMarker.hasMatch(latin1.decode(withLogo)),
            isTrue,
            reason: '${template.id}, ${orientation.id}',
          );
        }
      }
      expect(
        await CompanyLogo.rasterBytes('data:image/svg+xml;base64,PHN2Zz4='),
        isNull,
      );

      final pdfBytes = await SalarySlipPdfBuilder.buildPdf(
        data: slipData,
        templateId: SlipTemplateId.formalStandar,
      );
      expect(pdfBytes.length, greaterThan(1000));
      expect(imageMarker.hasMatch(latin1.decode(pdfBytes)), isFalse);

      final extracted = RustCoreBridge.instance.extractDocumentSync(pdfBytes);
      expect(extracted.totalPages, 1);
      expect(extracted.pages.first.textItems, isNotEmpty);

      // Find a text item to edit via Rust content-stream mutation
      final targetItem = extracted.pages.first.textItems.firstWhere(
        (item) => item.originalText.contains('EMP-2026'),
      );
      targetItem.text = targetItem.originalText.replaceAll(
        'EMP-2026',
        'EMP-9999',
      );

      final editedPdfBytes = RustCoreBridge.instance.editPdfBytesSync(
        pdfBytes,
        editsJsonList: [targetItem.toEditOperationJson()],
      );

      final reExtracted = RustCoreBridge.instance.extractDocumentSync(
        editedPdfBytes,
      );
      final texts = reExtracted.pages.first.textItems
          .map((e) => e.originalText)
          .toList();
      expect(texts.any((t) => t.contains('EMP-9999')), isTrue);
      expect(texts.any((t) => t.contains('EMP-2026')), isFalse);
    },
  );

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

    final imported = await SalarySlipRepository.instance.importBackupJson(
      backupJson,
    );
    expect(imported, 1);
    expect((await SalarySlipRepository.instance.listSlips()).length, 1);
  });

  test(
    'ThousandSeparatorFormatter formats Indonesian Rupiah digits cleanly',
    () {
      expect(ThousandSeparatorFormatter.formatDigits('15000000'), '15.000.000');
      expect(ThousandSeparatorFormatter.formatDigits('000250000'), '250.000');
      expect(ThousandSeparatorFormatter.formatDigits('0'), '0');
      expect(ThousandSeparatorFormatter.formatDigits('abc'), '');
    },
  );

  testWidgets(
    'Mobile home shortcuts, keyboard layout, and labeled PDF actions',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });

      await tester.runAsync(() async {
        await tester.pumpWidget(const MyToolsApp());
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();

      expect(find.text('Ruang kerja dokumen'), findsOneWidget);
      expect(find.text('Beranda').hitTestable(), findsOneWidget);
      expect(find.text('Pilih file PDF'), findsNothing);

      tester.view.physicalSize = const Size(320, 640);
      await tester.pump();
      expect(find.text('Ruang kerja dokumen').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(
        find
            .descendant(
              of: find.byType(HomeScreen),
              matching: find.text('Bank Statement'),
            )
            .hitTestable(),
      );
      await tester.pump();
      expect(find.text('Pilih file PDF'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Ruang kerja dokumen'), findsOneWidget);

      tester.view.physicalSize = const Size(375, 812);
      await tester.pump();
      await tester.tap(find.text('Slip gaji').hitTestable());
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Identitas perusahaan'), findsOneWidget);
      await tester.tap(find.text('Ke data karyawan'));
      await tester.pump();
      expect(find.text('Masukkan nama perusahaan.'), findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 440);
      await tester.pump();
      expect(find.text('Slip Gaji'), findsNothing);
      expect(find.text('Ke data karyawan').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.resetViewInsets();
      await tester.pump();
      expect(find.text('Slip Gaji').hitTestable(), findsOneWidget);

      await tester.tap(find.text('Beranda').hitTestable());
      await tester.pump();
      await tester.runAsync(() async {
        final historyShortcut = find.text('Riwayat slip gaji');
        await tester.ensureVisible(historyShortcut);
        await tester.tap(historyShortcut.hitTestable());
        await tester.pump(const Duration(milliseconds: 250));
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      expect(find.text('Riwayat Slip Gaji'), findsOneWidget);
      expect(find.textContaining('Total bersih'), findsOneWidget);
      expect(find.text('Siti Aminah'), findsOneWidget);

      const printingChannel = MethodChannel('net.nfet.printing');
      final messenger = tester.binding.defaultBinaryMessenger;
      Object? shared;
      messenger.setMockMethodCallHandler(printingChannel, (call) async {
        switch (call.method) {
          case 'printingInfo':
            return {'canPrint': true, 'canShare': true, 'canRaster': false};
          case 'sharePdf':
            shared = call.arguments;
            return 1;
          default:
            throw MissingPluginException(call.method);
        }
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(printingChannel, null),
      );

      tester.view.physicalSize = const Size(320, 640);
      await tester.pump();
      await tester.tap(find.text('Lihat PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Cetak PDF').hitTestable(), findsOneWidget);
      expect(find.text('Bagikan PDF').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Bagikan PDF'));
      await tester.pump();
      switch (shared) {
        case {
          'doc': final Uint8List bytes,
          'name': final String filename,
          'w': final double width,
          'h': final double height,
        }:
          expect(bytes.take(5), ascii.encode('%PDF-'));
          expect(filename, 'slip-gaji-NIK-01-2026-10.pdf');
          expect(width, greaterThan(0));
          expect(height, greaterThan(0));
        default:
          fail(
            'The share button did not pass a PDF and its anchor to the system.',
          );
      }

      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();

      expect(find.text('Riwayat Slip Gaji'), findsOneWidget);
      final editSlip = find.text('Edit');
      await tester.ensureVisible(editSlip);
      await tester.pump();
      await tester.tap(editSlip.hitTestable());
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.text('Ke data karyawan'));
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      expect(find.text('Nama karyawan *'), findsOneWidget);
      await tester.tap(find.text('Ke rincian gaji'));
      await tester.pump();
      expect(find.text('Rincian gaji'), findsOneWidget);
      final allowanceSection = find.text('Pendapatan tambahan');
      await tester.ensureVisible(allowanceSection);
      await tester.pump();
      expect(allowanceSection.hitTestable(), findsOneWidget);
      expect(find.text('Tunjangan jabatan').hitTestable(), findsNothing);

      await tester.tap(allowanceSection);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final allowanceField = find.ancestor(
        of: find.text('Tunjangan jabatan'),
        matching: find.byType(StudioCurrencyField),
      );
      expect(allowanceField, findsOneWidget);
      await tester.ensureVisible(allowanceField);
      final amountInput = find.descendant(
        of: allowanceField,
        matching: find.byType(TextField),
      );
      await tester.enterText(amountInput, '500000');
      await tester.pump();
      await tester.tap(find.text('Lihat pratinjau'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Pratinjau slip gaji'), findsOneWidget);
      expect(find.text('Riwayat').hitTestable(), findsNothing);
      expect(find.text('Perbarui slip').hitTestable(), findsOneWidget);
      expect(find.text('Bagikan PDF').hitTestable(), findsOneWidget);
      expect(find.text('Korporat · Tegak'), findsOneWidget);

      await tester.tap(find.text('Atur tampilan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('Mendatar'));
      await tester.pump();
      await tester.tap(find.text('Terapkan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Korporat · Mendatar'), findsOneWidget);

      await tester.tap(find.text('Kembali').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
      expect(find.text('Lihat pratinjau').hitTestable(), findsOneWidget);
      expect(find.text('Riwayat').hitTestable(), findsOneWidget);
      expect(tester.widget<TextField>(amountInput).controller?.text, '500.000');
      expect(tester.takeException(), isNull);
    },
  );

  for (final (kind, uploadTitle) in [
    (TaxDocumentKind.spt, 'Unggah SPT Induk'),
    (TaxDocumentKind.a1, 'Unggah bukti potong'),
  ]) {
    testWidgets('$uploadTitle has a visible PDF action on a compact screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: TaxDocumentScreen(kind: kind),
        ),
      );

      expect(find.text(uploadTitle).hitTestable(), findsOneWidget);
      expect(find.text('Pilih file PDF').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Company logo picker validates and keeps the selected image locally',
    (tester) async {
      final originalPicker = FilePickerPlatform.instance;
      final picker = _LogoPicker()
        ..file = _LogoFile(base64Decode(_testLogoBase64));
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = originalPicker);

      await tester.runAsync(() async {
        await tester.pumpWidget(const MyToolsApp());
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      await tester.tap(find.text('Slip gaji').hitTestable());
      await tester.pump();

      final pickLogo = find.text('Pilih logo');
      await tester.ensureVisible(pickLogo);
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(pickLogo.hitTestable());
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();
      expect(find.text('Ganti logo'), findsOneWidget);
      expect(find.text('Hapus logo'), findsOneWidget);

      picker.file = _LogoFile(Uint8List(CompanyLogo.maxFileBytes + 1));
      await tester.tap(find.text('Ganti logo').hitTestable());
      await tester.pump();
      expect(find.text(CompanyLogo.sizeError), findsOneWidget);
      expect(find.text('Hapus logo'), findsOneWidget);

      final next = find.text('Ke data karyawan');
      await tester.ensureVisible(next);
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(next.hitTestable());
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();

      final stored = await tester.runAsync(
        SalarySlipRepository.instance.loadSavedCompanyDefaults,
      );
      expect(stored?.logoBase64, startsWith('data:image/png;base64,'));
      expect(find.text('Data karyawan'), findsOneWidget);
      await tester.tap(find.text('Kembali').hitTestable());
      await tester.pump();
      await tester.ensureVisible(find.text('Hapus logo'));
      await tester.pump();
      await tester.tap(find.text('Hapus logo').hitTestable());
      await tester.pump();
      expect(find.text('Ganti logo'), findsNothing);
      expect(find.text('Pilih logo'), findsOneWidget);
    },
  );
}

class _LogoPicker extends FilePickerPlatform {
  PlatformFile? file;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['png', 'jpg', 'jpeg']);
    return file;
  }
}

final class _LogoFile extends PlatformFile {
  _LogoFile(this.bytes);

  final Uint8List bytes;

  @override
  String get name => 'logo.png';

  @override
  Uri get uri => Uri.file('/logo.png');

  @override
  Never get xFile => throw UnsupportedError('In-memory picker fixture');

  @override
  int lengthSync() => bytes.length;

  @override
  Future<int> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}
