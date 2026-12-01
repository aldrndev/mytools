import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/payroll_models.dart';
import '../services/salary_slip_db.dart';
import '../theme/app_theme.dart';
import '../widgets/salary_slip_preview.dart';
import '../widgets/studio_ui.dart';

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
        SnackBar(content: Text('$count slip gaji berhasil dipulihkan.')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengimpor backup: $err')));
    }
  }

  Future<void> _openFilterSheet() async {
    final nowYear = DateTime.now().year;
    final years = List.generate(6, (i) => nowYear - 2 + i);
    var tempMonth = _selectedMonth;
    var tempYear = _selectedYear;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return StudioSheetBody(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Filter Periode Arsip',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setSheetState(() {
                            tempMonth = null;
                            tempYear = null;
                          });
                        },
                        child: const Text('Semua Periode'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Semua Tahun'),
                            selected: tempYear == null,
                            onSelected: (_) =>
                                setSheetState(() => tempYear = null),
                          ),
                        ),
                        ...years.map((y) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('$y'),
                              selected: tempYear == y,
                              selectedColor: AppColors.emeraldPrimary
                                  .withValues(alpha: 0.22),
                              onSelected: (_) =>
                                  setSheetState(() => tempYear = y),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 12,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.5,
                        ),
                    itemBuilder: (_, idx) {
                      final m = idx + 1;
                      final selected = tempMonth == m;
                      return Material(
                        color: selected
                            ? AppColors.emeraldPrimary.withValues(alpha: 0.18)
                            : AppColors.bgElevated,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setSheetState(
                            () => tempMonth = selected ? null : m,
                          ),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected
                                    ? AppColors.emeraldBright
                                    : AppColors.borderSubtle,
                              ),
                            ),
                            child: Text(
                              kIndonesianMonths[idx],
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? AppColors.emeraldBright
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  StudioPrimaryButton(
                    label: 'Terapkan Filter',
                    color: AppColors.emeraldPrimary,
                    deepColor: AppColors.emeraldDeep,
                    onPressed: () {
                      setState(() {
                        _selectedMonth = tempMonth;
                        _selectedYear = tempYear;
                      });
                      Navigator.of(ctx).pop();
                      _reload();
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDelete(SavedSalarySlip slip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.borderStrong),
        ),
        title: const Text(
          'Hapus Arsip Slip Gaji?',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Text(
          'Hapus permanen slip ${slip.employeeName} (${slip.data.period.formatted}) dari penyimpanan SQLite perangkat?',
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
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
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slip.employeeName,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${slip.data.period.formatted} • ${slip.templateId.title}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          body: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: SalarySlipPreview(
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
    final hasActiveFilter = _selectedMonth != null || _selectedYear != null;

    final filterLabel = switch ((_selectedMonth, _selectedYear)) {
      (final int m, final int y) =>
        '${kIndonesianMonths[m - 1].substring(0, 3)} $y',
      (final int m, null) => kIndonesianMonths[m - 1].substring(0, 3),
      (null, final int y) => '$y',
      _ => 'Periode',
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          children: [
            StudioScreenHeader(
              title: 'Riwayat Slip Gaji',
              actions: [
                MenuAnchor(
                  menuChildren: [
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.file_upload_outlined),
                      onPressed: _importJsonBackup,
                      child: const Text('Impor candangan'),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.file_download_outlined),
                      onPressed: _slips.isEmpty ? null : _exportJsonBackup,
                      child: const Text('Ekspor cadangan'),
                    ),
                  ],
                  builder: (context, controller, child) => StudioActionPill(
                    icon: Icons.folder_copy_outlined,
                    label: 'Cadangan',
                    accentColor: AppColors.emeraldBright,
                    onTap: controller.isOpen
                        ? controller.close
                        : controller.open,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                children: [
                  // Search & Period Filter Bar
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => _reload(),
                          style: const TextStyle(fontSize: 13.5),
                          decoration: InputDecoration(
                            labelText: 'Cari slip gaji',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 19,
                              color: AppColors.textMuted,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Hapus pencarian',
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      _reload();
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StudioActionPill(
                        icon: Icons.calendar_month_outlined,
                        label: filterLabel,
                        active: hasActiveFilter,
                        accentColor: AppColors.emeraldBright,
                        onTap: _openFilterSheet,
                      ),
                    ],
                  ),
                  if (_slips.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${_slips.length} slip · $uniqueEmp karyawan · Total bersih ${formatRupiah(totalNet)}',
                        style: AppTextStyles.bodySecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.emeraldBright,
                      ),
                    )
                  : _slips.isEmpty
                  ? _buildEmptyVaultState(hasActiveFilter)
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                      itemCount: _slips.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final slip = _slips[idx];
                        return _PayslipStubCard(
                          slip: slip,
                          onPreviewPdf: () => _openPdfSheet(slip),
                          onEdit: () => widget.onEditSlip(slip),
                          onDelete: () => _confirmDelete(slip),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyVaultState(bool hasActiveFilter) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: StudioSurfaceCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.emeraldPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.emeraldPrimary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    size: 26,
                    color: AppColors.emeraldBright,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  hasActiveFilter || _searchCtrl.text.isNotEmpty
                      ? 'Slip tidak ditemukan'
                      : 'Belum ada slip gaji',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.25,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  hasActiveFilter || _searchCtrl.text.isNotEmpty
                      ? 'Coba kata kunci atau periode lain.'
                      : 'Slip yang Anda simpan akan muncul di sini.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySecondary,
                ),
                const SizedBox(height: 18),
                if (hasActiveFilter || _searchCtrl.text.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _searchCtrl.clear();
                        _selectedMonth = null;
                        _selectedYear = null;
                      });
                      _reload();
                    },
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                    label: const Text('Reset filter'),
                  )
                else
                  StudioPrimaryButton(
                    label: 'Buat slip gaji',
                    icon: Icons.add_rounded,
                    color: AppColors.emeraldPrimary,
                    deepColor: AppColors.emeraldDeep,
                    onPressed: widget.onCreateNew,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PayslipStubCard extends StatelessWidget {
  const _PayslipStubCard({
    required this.slip,
    required this.onPreviewPdf,
    required this.onEdit,
    required this.onDelete,
  });

  final SavedSalarySlip slip;
  final VoidCallback onPreviewPdf;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return StudioSurfaceCard(
      padding: EdgeInsets.zero,
      onTap: onPreviewPdf,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(slip.employeeName, style: AppTextStyles.sectionTitle),
                const SizedBox(height: 4),
                Text(
                  '${slip.employeeId} · ${slip.companyName}',
                  style: AppTextStyles.bodySecondary,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      slip.data.period.formatted,
                      style: AppTextStyles.bodySecondary,
                    ),
                    Text(
                      formatRupiah(slip.netSalary),
                      style: AppTextStyles.tabularFigures.copyWith(
                        color: AppColors.emeraldBright,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Wrap(
              spacing: 6,
              children: [
                TextButton.icon(
                  onPressed: onPreviewPdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: const Text('Lihat PDF'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.emeraldBright,
                  ),
                ),
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                  ),
                ),
                TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: const Text('Hapus'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.dangerRed,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
