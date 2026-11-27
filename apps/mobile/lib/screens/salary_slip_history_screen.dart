import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/payroll_models.dart';
import '../services/salary_slip_db.dart';
import '../services/salary_slip_pdf_builder.dart';
import '../theme/app_theme.dart';

class SalarySlipHistoryScreen extends StatefulWidget {
  const SalarySlipHistoryScreen({
    super.key,
    required this.onEditSlip,
    required this.onCreateNew,
    this.refreshToken = 0,
  });

  final ValueChanged<SavedSalarySlip> onEditSlip;
  final VoidCallback onCreateNew;
  final int refreshToken;

  @override
  State<SalarySlipHistoryScreen> createState() =>
      _SalarySlipHistoryScreenState();
}

class _SalarySlipHistoryScreenState extends State<SalarySlipHistoryScreen> {
  final _searchCtrl = TextEditingController();
  int? _selectedMonth;
  int? _selectedYear;
  List<SavedSalarySlip> _slips = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant SalarySlipHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshToken != oldWidget.refreshToken) {
      _reload();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final items = await SalarySlipRepository.instance.listSlips(
        search: _searchCtrl.text,
        month: _selectedMonth,
        year: _selectedYear,
      );
      if (!mounted) return;
      setState(() {
        _slips = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _exportJsonBackup() async {
    final json = await SalarySlipRepository.instance.exportBackupJson();
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final filePath = p.join(dir.path, 'salary-slips-backup-$stamp.json');
    await File(filePath).writeAsString(json, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath, mimeType: 'application/json')],
        subject: 'Backup Riwayat Slip Gaji',
      ),
    );
  }

  Future<void> _importJsonBackup() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Impor Backup JSON Slip Gaji',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked == null) return;

    try {
      final raw = utf8.decode(await picked.readAsBytes());
      final count = await SalarySlipRepository.instance.importBackupJson(raw);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count slip gaji berhasil diimpor.')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengimpor backup: $err')),
      );
    }
  }

  Future<void> _confirmDelete(SavedSalarySlip slip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        title: const Text('Hapus Slip Gaji?'),
        content: Text(
          'Hapus slip gaji ${slip.employeeName} (${slip.data.period.formatted}) dari penyimpanan lokal?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await SalarySlipRepository.instance.deleteSlip(slip.id);
      await _reload();
    }
  }

  void _openPdfSheet(SavedSalarySlip slip) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            title: Text(
              '${slip.employeeName} • ${slip.data.period.formatted}',
              style: const TextStyle(fontSize: 16),
            ),
          ),
          body: PdfPreview(
            pdfFileName:
                'slip-gaji-${slip.employeeId}-${slip.periodYear}-${slip.periodMonth}.pdf',
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            build: (_) => SalarySlipPdfBuilder.buildPdf(
              data: slip.data,
              templateId: slip.templateId,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalNet = _slips.fold<int>(0, (sum, s) => sum + s.netSalary);
    final uniqueEmp = _slips.map((s) => s.employeeId).toSet().length;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Riwayat Slip Gaji',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              'Tersimpan permanen di SQLite perangkat (Offline)',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Impor Backup JSON',
            onPressed: _importJsonBackup,
            icon: const Icon(Icons.file_upload_outlined),
          ),
          IconButton(
            tooltip: 'Ekspor Backup JSON',
            onPressed: _slips.isEmpty ? null : _exportJsonBackup,
            icon: const Icon(Icons.file_download_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatChip(
                        label: 'Total Slip',
                        value: '${_slips.length}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatChip(
                        label: 'Karyawan',
                        value: '$uniqueEmp',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: _StatChip(
                        label: 'Total Net',
                        value: formatRupiah(totalNet),
                        highlight: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => _reload(),
                        decoration: const InputDecoration(
                          hintText: 'Cari nama, NIK, atau perusahaan...',
                          prefixIcon: Icon(Icons.search, size: 20),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PopupMenuButton<int?>(
                      tooltip: 'Filter Bulan',
                      initialValue: _selectedMonth,
                      onSelected: (m) {
                        setState(() => _selectedMonth = m == 0 ? null : m);
                        _reload();
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 0, child: Text('Semua Bulan')),
                        for (var i = 0; i < 12; i++)
                          PopupMenuItem(
                            value: i + 1,
                            child: Text(kIndonesianMonths[i]),
                          ),
                      ],
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppColors.bgElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _selectedMonth == null
                              ? 'Bulan'
                              : kIndonesianMonths[_selectedMonth! - 1]
                                  .substring(0, 3),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PopupMenuButton<int>(
                      tooltip: 'Filter Tahun',
                      onSelected: (y) {
                        setState(() => _selectedYear = y == 0 ? null : y);
                        _reload();
                      },
                      itemBuilder: (_) {
                        final nowYear = DateTime.now().year;
                        return [
                          const PopupMenuItem(
                            value: 0,
                            child: Text('Semua Tahun'),
                          ),
                          for (var i = 0; i < 6; i++)
                            PopupMenuItem(
                              value: nowYear - 2 + i,
                              child: Text('${nowYear - 2 + i}'),
                            ),
                        ];
                      },
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppColors.bgElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _selectedYear == null ? 'Tahun' : '$_selectedYear',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _slips.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.receipt_long_outlined,
                                size: 48,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Belum ada riwayat slip gaji',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.emeraldPrimary,
                                ),
                                onPressed: widget.onCreateNew,
                                icon: const Icon(Icons.add),
                                label: const Text('Buat Slip Gaji'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: _slips.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final slip = _slips[idx];
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _openPdfSheet(slip),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            slip.employeeName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${slip.employeeId} • ${slip.companyName}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.bgElevated,
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                            ),
                                            child: Text(
                                              slip.data.period.formatted,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: AppColors.emeraldPrimary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          formatRupiah(slip.netSalary),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            color: AppColors.emeraldPrimary,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              tooltip: 'Preview & Cetak PDF',
                                              onPressed: () =>
                                                  _openPdfSheet(slip),
                                              icon: const Icon(
                                                Icons.picture_as_pdf_outlined,
                                                size: 20,
                                              ),
                                            ),
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              tooltip: 'Edit Slip',
                                              onPressed: () =>
                                                  widget.onEditSlip(slip),
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 20,
                                              ),
                                            ),
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              tooltip: 'Hapus',
                                              onPressed: () =>
                                                  _confirmDelete(slip),
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 20,
                                                color: AppColors.dangerRed,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.emeraldPrimary.withValues(alpha: 0.12)
            : AppColors.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? AppColors.emeraldPrimary.withValues(alpha: 0.35)
              : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: highlight
                  ? AppColors.emeraldPrimary
                  : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
