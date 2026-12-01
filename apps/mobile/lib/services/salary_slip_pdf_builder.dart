import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/payroll_models.dart';
import 'company_logo.dart';

class _LineItem {
  const _LineItem(this.label, this.amount);
  final String label;
  final int amount;
}

/// Generates crisp, vector A4 PDF bytes natively in Dart (offline, zero WebView/HTML).
class SalarySlipPdfBuilder {
  static Future<Uint8List> buildPdf({
    required SalarySlipData data,
    required SlipTemplateId templateId,
  }) async {
    final doc = pw.Document(
      title: 'Slip Gaji - ${data.employee.name} (${data.period.formatted})',
      author: data.company.name,
    );

    final pageFormat = data.orientation == SlipOrientation.landscape
        ? PdfPageFormat.a4.landscape
        : PdfPageFormat.a4;

    final earningsItems = <_LineItem>[
      _LineItem('Gaji Pokok', data.earnings.basicSalary),
      _LineItem('Tunjangan Jabatan', data.earnings.positionAllowance),
      _LineItem('Tunjangan Transport', data.earnings.transportAllowance),
      _LineItem('Tunjangan Makan', data.earnings.mealAllowance),
      _LineItem('Tunjangan Perumahan', data.earnings.housingAllowance),
      _LineItem('Tunjangan Komunikasi', data.earnings.communicationAllowance),
      _LineItem('Lembur', data.earnings.overtime),
      _LineItem('Bonus', data.earnings.bonus),
      _LineItem('THR', data.earnings.thr),
      for (final e in data.earnings.otherEarnings) _LineItem(e.name, e.amount),
    ].where((item) => item.amount > 0).toList();

    final d = data.calculatedDeductions;
    final deductionItems = <_LineItem>[
      _LineItem('PPh 21', d.pph21),
      _LineItem('BPJS Kesehatan', d.bpjsKesehatanEmployee),
      _LineItem('BPJS JHT (2%)', d.bpjsJhtEmployee),
      _LineItem('BPJS JP (1%)', d.bpjsJpEmployee),
      for (final c in d.customDeductions) _LineItem(c.name, c.amount),
    ].where((item) => item.amount > 0).toList();

    final logoBytes = await CompanyLogo.rasterBytes(data.company.logoBase64);
    final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 38),
        build: (context) {
          switch (templateId) {
            case SlipTemplateId.formalCompact:
              return _buildCompactLayout(
                data,
                earningsItems,
                deductionItems,
                logo,
              );
            case SlipTemplateId.formalCorporate:
              return _buildCorporateLayout(
                data,
                earningsItems,
                deductionItems,
                logo,
              );
            case SlipTemplateId.formalStandar:
              return _buildStandardLayout(
                data,
                earningsItems,
                deductionItems,
                logo,
              );
          }
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildStandardLayout(
    SalarySlipData data,
    List<_LineItem> earnings,
    List<_LineItem> deductions,
    pw.MemoryImage? logo,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey900, width: 1.8),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _companyBlock(data.company, logo),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Rincian Pembayaran Penghasilan Pegawai',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    data.period.formatted,
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey800,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Pribadi & Rahasia',
                    style: pw.TextStyle(
                      fontSize: 8.5,
                      fontStyle: pw.FontStyle.italic,
                      color: PdfColors.grey600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 10),
        _employeeGrid(data.employee),
        pw.SizedBox(height: 16),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _sectionTable(
                'PENDAPATAN',
                earnings,
                data.grossSalary,
                'Total Pendapatan',
              ),
            ),
            pw.SizedBox(width: 22),
            pw.Expanded(
              child: _sectionTable(
                'POTONGAN',
                deductions,
                data.calculatedDeductions.totalEmployeeDeductions,
                'Total Potongan',
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        _netPayBanner(data.netSalary),
        pw.SizedBox(height: 22),
        _footerNote(),
      ],
    );
  }

  static pw.Widget _buildCorporateLayout(
    SalarySlipData data,
    List<_LineItem> earnings,
    List<_LineItem> deductions,
    pw.MemoryImage? logo,
  ) {
    final twoCols = data.orientation == SlipOrientation.landscape;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _companyBlock(data.company, logo),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey900, width: 1.8),
              bottom: pw.BorderSide(color: PdfColors.grey900, width: 1.8),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'SLIP GAJI KARYAWAN',
                style: pw.TextStyle(
                  fontSize: 10.5,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              pw.Text(
                data.period.formatted,
                style: const pw.TextStyle(fontSize: 10.5),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 12),
        _employeeGrid(data.employee),
        pw.SizedBox(height: 14),
        if (twoCols)
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _sectionTable(
                  'PENDAPATAN',
                  earnings,
                  data.grossSalary,
                  'Total',
                ),
              ),
              pw.SizedBox(width: 18),
              pw.Expanded(
                child: _sectionTable(
                  'POTONGAN',
                  deductions,
                  data.calculatedDeductions.totalEmployeeDeductions,
                  'Total',
                ),
              ),
            ],
          )
        else ...[
          _sectionTable('PENDAPATAN', earnings, data.grossSalary, 'Total'),
          pw.SizedBox(height: 14),
          _sectionTable(
            'POTONGAN',
            deductions,
            data.calculatedDeductions.totalEmployeeDeductions,
            'Total',
          ),
        ],
        pw.SizedBox(height: 18),
        _netPayBanner(data.netSalary),
        pw.SizedBox(height: 20),
        _footerNote(),
      ],
    );
  }

  static pw.Widget _buildCompactLayout(
    SalarySlipData data,
    List<_LineItem> earnings,
    List<_LineItem> deductions,
    pw.MemoryImage? logo,
  ) {
    final inlineParts = <String>[
      'NIK: ${data.employee.employeeId}',
      'Nama: ${data.employee.name}',
      if (data.employee.position.isNotEmpty)
        'Posisi: ${data.employee.position}',
      if (data.employee.department.isNotEmpty)
        'Departemen: ${data.employee.department}',
    ];

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _companyBlock(data.company, logo),
              pw.Text(
                data.period.formatted,
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          inlineParts.join('  |  '),
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800),
        ),
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _sectionTable(
                'Pendapatan',
                earnings,
                data.grossSalary,
                'Total',
                compact: true,
              ),
            ),
            pw.SizedBox(width: 16),
            pw.Expanded(
              child: _sectionTable(
                'Potongan',
                deductions,
                data.calculatedDeductions.totalEmployeeDeductions,
                'Total',
                compact: true,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey700, width: 1.2),
              bottom: pw.BorderSide(color: PdfColors.grey700, width: 1.2),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'GAJI BERSIH',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                formatRupiah(data.netSalary),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),
        _footerNote(),
      ],
    );
  }

  static pw.Widget _companyBlock(CompanyInfo company, pw.MemoryImage? logo) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (logo != null) ...[
          pw.Image(
            logo,
            width: 106,
            height: 32,
            fit: pw.BoxFit.contain,
            alignment: pw.Alignment.centerLeft,
          ),
          pw.SizedBox(height: 5),
        ],
        pw.Text(
          company.name.isEmpty ? 'Perusahaan' : company.name,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
        if (company.address.isNotEmpty) ...[
          pw.SizedBox(height: 2),
          pw.Text(
            company.address,
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        ],
      ],
    );
  }

  static pw.Widget _employeeGrid(EmployeeInfo emp) {
    final left = <(String, String)>[
      ('NIK', emp.employeeId),
      ('Nama', emp.name),
      ('PTKP', emp.ptkpStatus.code),
    ];
    final right = <(String, String)>[
      if (emp.position.isNotEmpty) ('Posisi', emp.position),
      if (emp.department.isNotEmpty) ('Departemen', emp.department),
      if (emp.bankName.isNotEmpty && emp.bankAccount.isNotEmpty)
        ('Rekening', '${emp.bankName} - ${emp.bankAccount}'),
    ];

    final rowsCount = left.length > right.length ? left.length : right.length;
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey800, width: 1.2),
          bottom: pw.BorderSide(color: PdfColors.grey800, width: 1.2),
        ),
      ),
      child: pw.Column(
        children: List.generate(rowsCount, (i) {
          final l = i < left.length ? left[i] : null;
          final r = i < right.length ? right[i] : null;
          return pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: l != null ? _kvRow(l.$1, l.$2) : pw.SizedBox(),
                ),
                pw.SizedBox(width: 24),
                pw.Expanded(
                  child: r != null ? _kvRow(r.$1, r.$2) : pw.SizedBox(),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  static pw.Widget _kvRow(String key, String value) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 68,
          child: pw.Text(
            key,
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey800),
          ),
        ),
        pw.Text(':  ', style: const pw.TextStyle(fontSize: 9.5)),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
          ),
        ),
      ],
    );
  }

  static pw.Widget _sectionTable(
    String title,
    List<_LineItem> items,
    int total,
    String totalLabel, {
    bool compact = false,
  }) {
    final fontSize = compact ? 8.5 : 9.5;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 5),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey900, width: 1.2),
              bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
            ),
          ),
          child: pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: compact ? 9.5 : 10.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        if (items.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 4),
            child: pw.Text(
              '-',
              style: pw.TextStyle(fontSize: fontSize, color: PdfColors.grey600),
            ),
          )
        else
          for (final item in items)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      item.label,
                      style: pw.TextStyle(fontSize: fontSize),
                    ),
                  ),
                  pw.Text(
                    formatRupiah(item.amount),
                    style: pw.TextStyle(
                      fontSize: fontSize,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        pw.SizedBox(height: 4),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey900, width: 1.2),
              bottom: pw.BorderSide(color: PdfColors.grey900, width: 1.2),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                totalLabel,
                style: pw.TextStyle(
                  fontSize: compact ? 9 : 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                formatRupiah(total),
                style: pw.TextStyle(
                  fontSize: compact ? 9 : 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _netPayBanner(int netSalary) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 10),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey900, width: 1.8),
          bottom: pw.BorderSide(color: PdfColors.grey900, width: 1.8),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Take Home Pay',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            formatRupiah(netSalary),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  static pw.Widget _footerNote() {
    return pw.Text(
      'This e-slip does not require a signature',
      style: pw.TextStyle(
        fontSize: 8.5,
        fontStyle: pw.FontStyle.italic,
        color: PdfColors.grey600,
      ),
    );
  }
}
