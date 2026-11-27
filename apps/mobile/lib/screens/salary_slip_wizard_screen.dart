import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../models/payroll_models.dart';
import '../services/rust_core_bridge.dart';
import '../services/salary_slip_db.dart';
import '../services/salary_slip_pdf_builder.dart';
import '../theme/app_theme.dart';

class SalarySlipWizardScreen extends StatefulWidget {
  const SalarySlipWizardScreen({
    super.key,
    this.editingSlip,
    this.onSavedToHistory,
    this.onClearEditing,
  });

  final SavedSalarySlip? editingSlip;
  final VoidCallback? onSavedToHistory;
  final VoidCallback? onClearEditing;

  @override
  State<SalarySlipWizardScreen> createState() => _SalarySlipWizardScreenState();
}

class _SalarySlipWizardScreenState extends State<SalarySlipWizardScreen> {
  int _step = 0;
  String? _editingRecordId;

  // Controllers — Company
  final _companyNameCtrl = TextEditingController();
  final _companyAddressCtrl = TextEditingController();

  // Controllers — Employee
  final _empNameCtrl = TextEditingController();
  final _empIdCtrl = TextEditingController();
  final _empPositionCtrl = TextEditingController();
  final _empDeptCtrl = TextEditingController();
  final _empBankNameCtrl = TextEditingController();
  final _empBankAccountCtrl = TextEditingController();
  PtkpStatus _ptkp = PtkpStatus.tk0;
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;

  // Controllers — Earnings & Deductions
  final _basicSalaryCtrl = TextEditingController();
  final _posAllowCtrl = TextEditingController();
  final _transAllowCtrl = TextEditingController();
  final _mealAllowCtrl = TextEditingController();
  final _housingAllowCtrl = TextEditingController();
  final _commAllowCtrl = TextEditingController();
  final _overtimeCtrl = TextEditingController();
  final _bonusCtrl = TextEditingController();
  final _thrCtrl = TextEditingController();

  bool _includeBpjsKes = true;
  bool _includeBpjsTk = true;
  final List<CustomAmountItem> _customDeductions = [];

  SlipTemplateId _templateId = SlipTemplateId.formalStandar;
  SlipOrientation _orientation = SlipOrientation.portrait;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.editingSlip != null) {
      _hydrateFromSaved(widget.editingSlip!);
    } else {
      _loadCompanyAutoFill();
    }
  }

  @override
  void didUpdateWidget(covariant SalarySlipWizardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editingSlip != null &&
        widget.editingSlip?.id != oldWidget.editingSlip?.id) {
      _hydrateFromSaved(widget.editingSlip!);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _companyNameCtrl,
      _companyAddressCtrl,
      _empNameCtrl,
      _empIdCtrl,
      _empPositionCtrl,
      _empDeptCtrl,
      _empBankNameCtrl,
      _empBankAccountCtrl,
      _basicSalaryCtrl,
      _posAllowCtrl,
      _transAllowCtrl,
      _mealAllowCtrl,
      _housingAllowCtrl,
      _commAllowCtrl,
      _overtimeCtrl,
      _bonusCtrl,
      _thrCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCompanyAutoFill() async {
    try {
      final saved =
          await SalarySlipRepository.instance.loadSavedCompanyDefaults();
      if (!mounted || _editingRecordId != null) return;
      if (_companyNameCtrl.text.isEmpty && saved.name.isNotEmpty) {
        setState(() {
          _companyNameCtrl.text = saved.name;
          _companyAddressCtrl.text = saved.address;
        });
      }
    } catch (_) {}
  }

  void _hydrateFromSaved(SavedSalarySlip slip) {
    final d = slip.data;
    setState(() {
      _editingRecordId = slip.id;
      _step = 0;
      _companyNameCtrl.text = d.company.name;
      _companyAddressCtrl.text = d.company.address;
      _empNameCtrl.text = d.employee.name;
      _empIdCtrl.text = d.employee.employeeId;
      _empPositionCtrl.text = d.employee.position;
      _empDeptCtrl.text = d.employee.department;
      _empBankNameCtrl.text = d.employee.bankName;
      _empBankAccountCtrl.text = d.employee.bankAccount;
      _ptkp = d.employee.ptkpStatus;
      _month = d.period.month;
      _year = d.period.year;

      _basicSalaryCtrl.text = _intToField(d.earnings.basicSalary);
      _posAllowCtrl.text = _intToField(d.earnings.positionAllowance);
      _transAllowCtrl.text = _intToField(d.earnings.transportAllowance);
      _mealAllowCtrl.text = _intToField(d.earnings.mealAllowance);
      _housingAllowCtrl.text = _intToField(d.earnings.housingAllowance);
      _commAllowCtrl.text = _intToField(d.earnings.communicationAllowance);
      _overtimeCtrl.text = _intToField(d.earnings.overtime);
      _bonusCtrl.text = _intToField(d.earnings.bonus);
      _thrCtrl.text = _intToField(d.earnings.thr);

      _includeBpjsKes = d.deductionsConfig.includeBpjsKesehatan;
      _includeBpjsTk = d.deductionsConfig.includeBpjsKetenagakerjaan;
      _customDeductions
        ..clear()
        ..addAll(d.deductionsConfig.customDeductions);

      _templateId = slip.templateId;
      _orientation = d.orientation;
    });
  }

  String _intToField(int v) => v <= 0 ? '' : '$v';
  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Earnings get _currentEarnings => Earnings(
        basicSalary: _parseInt(_basicSalaryCtrl),
        positionAllowance: _parseInt(_posAllowCtrl),
        transportAllowance: _parseInt(_transAllowCtrl),
        mealAllowance: _parseInt(_mealAllowCtrl),
        housingAllowance: _parseInt(_housingAllowCtrl),
        communicationAllowance: _parseInt(_commAllowCtrl),
        overtime: _parseInt(_overtimeCtrl),
        bonus: _parseInt(_bonusCtrl),
        thr: _parseInt(_thrCtrl),
      );

  DeductionsConfig get _currentDeductionsConfig => DeductionsConfig(
        includeBpjsKesehatan: _includeBpjsKes,
        includeBpjsKetenagakerjaan: _includeBpjsTk,
        customDeductions: List.unmodifiable(_customDeductions),
      );

  PayrollCalculationResult get _liveCalculation {
    return RustCoreBridge.instance.calculatePayrollSync(
      earnings: _currentEarnings,
      deductionsConfig: _currentDeductionsConfig,
      ptkpStatus: _ptkp,
    );
  }

  SalarySlipData _buildSlipData() {
    final calc = _liveCalculation;
    return SalarySlipData(
      company: CompanyInfo(
        name: _companyNameCtrl.text.trim(),
        address: _companyAddressCtrl.text.trim(),
      ),
      employee: EmployeeInfo(
        name: _empNameCtrl.text.trim(),
        employeeId: _empIdCtrl.text.trim(),
        position: _empPositionCtrl.text.trim(),
        department: _empDeptCtrl.text.trim(),
        ptkpStatus: _ptkp,
        bankName: _empBankNameCtrl.text.trim(),
        bankAccount: _empBankAccountCtrl.text.trim(),
      ),
      period: PayrollPeriod(month: _month, year: _year),
      earnings: _currentEarnings,
      deductionsConfig: _currentDeductionsConfig,
      calculatedDeductions: calc.deductions,
      grossSalary: calc.grossSalary,
      netSalary: calc.netSalary,
      generatedAt: DateTime.now().toUtc().toIso8601String(),
      orientation: _orientation,
    );
  }

  void _resetForm() {
    widget.onClearEditing?.call();
    setState(() {
      _editingRecordId = null;
      _step = 0;
      _empNameCtrl.clear();
      _empIdCtrl.clear();
      _empPositionCtrl.clear();
      _empDeptCtrl.clear();
      _empBankNameCtrl.clear();
      _empBankAccountCtrl.clear();
      _ptkp = PtkpStatus.tk0;
      _basicSalaryCtrl.clear();
      _posAllowCtrl.clear();
      _transAllowCtrl.clear();
      _mealAllowCtrl.clear();
      _housingAllowCtrl.clear();
      _commAllowCtrl.clear();
      _overtimeCtrl.clear();
      _bonusCtrl.clear();
      _thrCtrl.clear();
      _customDeductions.clear();
    });
  }

  bool _validateCurrentStep() {
    if (_step == 0 && _companyNameCtrl.text.trim().isEmpty) {
      _showSnack('Nama perusahaan wajib diisi.');
      return false;
    }
    if (_step == 1 &&
        (_empNameCtrl.text.trim().isEmpty || _empIdCtrl.text.trim().isEmpty)) {
      _showSnack('Nama dan NIK/ID karyawan wajib diisi.');
      return false;
    }
    if (_step == 2 && _parseInt(_basicSalaryCtrl) <= 0) {
      _showSnack('Gaji pokok harus lebih besar dari Rp 0.');
      return false;
    }
    return true;
  }

  Future<void> _handleNext() async {
    if (!_validateCurrentStep()) return;
    if (_step == 0) {
      await SalarySlipRepository.instance.saveCompanyDefaults(
        CompanyInfo(
          name: _companyNameCtrl.text.trim(),
          address: _companyAddressCtrl.text.trim(),
        ),
      );
    }
    setState(() => _step = (_step + 1).clamp(0, 3));
  }

  Future<void> _saveToSqlite() async {
    setState(() => _isSaving = true);
    try {
      final slipData = _buildSlipData();
      final saved = await SalarySlipRepository.instance.saveOrUpdateSlip(
        existingId: _editingRecordId,
        data: slipData,
        templateId: _templateId,
      );
      if (!mounted) return;
      setState(() {
        _editingRecordId = saved.id;
        _isSaving = false;
      });
      _showSnack('Slip gaji tersimpan di SQLite lokal.');
      widget.onSavedToHistory?.call();
    } catch (err) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnack('Gagal menyimpan slip gaji: $err');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _addCustomDeductionDialog() async {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final item = await showModalBottomSheet<CustomAmountItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, inset + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Tambah Potongan Lain',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nama Potongan (mis. Kasbon / Koperasi)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Nominal (Rp)',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  final amt = int.tryParse(amountCtrl.text) ?? 0;
                  if (nameCtrl.text.trim().isNotEmpty && amt > 0) {
                    Navigator.of(ctx).pop(
                      CustomAmountItem(
                        name: nameCtrl.text.trim(),
                        amount: amt,
                      ),
                    );
                  }
                },
                child: const Text('Tambahkan'),
              ),
            ],
          ),
        );
      },
    );

    if (item != null && mounted) {
      setState(() => _customDeductions.add(item));
    }
  }

  @override
  Widget build(BuildContext context) {
    const stepLabels = ['Perusahaan', 'Karyawan', 'Gaji & Pajak', 'PDF'];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _editingRecordId != null ? 'Edit Slip Gaji' : 'Slip Gaji Generator',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const Text(
              'PPh 21 TER & BPJS via Rust Engine • Vector PDF',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _resetForm,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Baru'),
          ),
        ],
      ),
      body: Column(
        children: [
          // Stepper indicator bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Row(
              children: List.generate(stepLabels.length, (i) {
                final active = i == _step;
                final done = i < _step;
                return Expanded(
                  child: GestureDetector(
                    onTap: i <= _step ? () => setState(() => _step = i) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        children: [
                          Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: active || done
                                  ? AppColors.emeraldPrimary
                                  : AppColors.borderSubtle,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            stepLabels[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                              color: active
                                  ? AppColors.emeraldPrimary
                                  : done
                                      ? AppColors.textPrimary
                                      : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          Expanded(
            child: _step == 3
                ? _buildPreviewStep()
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: switch (_step) {
                        0 => _buildCompanyStep(),
                        1 => _buildEmployeeStep(),
                        _ => _buildSalaryStep(),
                      },
                    ),
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: AppColors.bgSurface,
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _step -= 1),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: const Text('Kembali'),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: _step < 3
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emeraldPrimary,
                            ),
                            onPressed: _handleNext,
                            icon: const Icon(Icons.arrow_forward, size: 18),
                            label: const Text('Lanjutkan'),
                          )
                        : FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emeraldPrimary,
                            ),
                            onPressed: _isSaving ? null : _saveToSqlite,
                            icon: const Icon(Icons.save_outlined, size: 18),
                            label: Text(
                              _editingRecordId != null
                                  ? 'Perbarui Riwayat'
                                  : 'Simpan ke Riwayat',
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyStep() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Identitas Perusahaan',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Otomatis disimpan secara lokal untuk pembuatan slip berikutnya.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _companyNameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Perusahaan *',
                hintText: 'PT Nusantara Teknologi',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _companyAddressCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat Perusahaan (Opsional)',
                hintText: 'Jl. Jend. Sudirman Kav. 52, Jakarta',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmployeeStep() {
    final currentYear = DateTime.now().year;
    final years = List.generate(7, (i) => currentYear - 3 + i);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Data Karyawan & Periode',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<int>(
                    initialValue: _month,
                    decoration: const InputDecoration(labelText: 'Bulan'),
                    items: List.generate(12, (idx) {
                      return DropdownMenuItem(
                        value: idx + 1,
                        child: Text(kIndonesianMonths[idx]),
                      );
                    }),
                    onChanged: (v) => setState(() => _month = v ?? _month),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    initialValue: years.contains(_year) ? _year : currentYear,
                    decoration: const InputDecoration(labelText: 'Tahun'),
                    items: years
                        .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                        .toList(),
                    onChanged: (v) => setState(() => _year = v ?? _year),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _empNameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama Lengkap *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _empIdCtrl,
              decoration: const InputDecoration(labelText: 'NIK / ID Karyawan *'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<PtkpStatus>(
              initialValue: _ptkp,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Status PTKP (Tarif PPh 21 TER)',
              ),
              items: PtkpStatus.values
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(
                        s.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _ptkp = v ?? PtkpStatus.tk0),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _empPositionCtrl,
                    decoration: const InputDecoration(labelText: 'Jabatan'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _empDeptCtrl,
                    decoration: const InputDecoration(labelText: 'Departemen'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _empBankNameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Bank'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _empBankAccountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'No. Rekening'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSalaryStep() {
    final calc = _liveCalculation;
    final d = calc.deductions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sticky-style summary card at top of salary step
        Card(
          color: AppColors.emeraldPrimary.withValues(alpha: 0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: AppColors.emeraldPrimary.withValues(alpha: 0.4),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Take Home Pay',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.emeraldPrimary,
                      ),
                    ),
                    Text(
                      formatRupiah(calc.netSalary),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.emeraldPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20, color: AppColors.borderSubtle),
                _summaryRow('Gaji Kotor (Gross)', formatRupiah(calc.grossSalary)),
                _summaryRow('PPh 21 (${_ptkp.code})', '-${formatRupiah(d.pph21)}'),
                if (_includeBpjsKes)
                  _summaryRow(
                    'BPJS Kesehatan (1%)',
                    '-${formatRupiah(d.bpjsKesehatanEmployee)}',
                  ),
                if (_includeBpjsTk) ...[
                  _summaryRow(
                    'BPJS JHT (2%)',
                    '-${formatRupiah(d.bpjsJhtEmployee)}',
                  ),
                  _summaryRow(
                    'BPJS JP (1%)',
                    '-${formatRupiah(d.bpjsJpEmployee)}',
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Komponen Pendapatan',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                _currencyField(_basicSalaryCtrl, 'Gaji Pokok *'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _currencyField(_posAllowCtrl, 'Tunj. Jabatan'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _currencyField(_transAllowCtrl, 'Tunj. Transport'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _currencyField(_mealAllowCtrl, 'Tunj. Makan'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _currencyField(_housingAllowCtrl, 'Tunj. Rumah'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _currencyField(_commAllowCtrl, 'Tunj. Komunikasi'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _currencyField(_overtimeCtrl, 'Lembur')),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _currencyField(_bonusCtrl, 'Bonus')),
                    const SizedBox(width: 10),
                    Expanded(child: _currencyField(_thrCtrl, 'THR')),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Konfigurasi Potongan',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _includeBpjsKes,
                  activeTrackColor: AppColors.emeraldPrimary,
                  title: const Text(
                    'BPJS Kesehatan (1% Karyawan)',
                    style: TextStyle(fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Batas maksimal upah Rp 12.000.000',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  onChanged: (v) => setState(() => _includeBpjsKes = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _includeBpjsTk,
                  activeTrackColor: AppColors.emeraldPrimary,
                  title: const Text(
                    'BPJS Ketenagakerjaan (JHT 2% + JP 1%)',
                    style: TextStyle(fontSize: 14),
                  ),
                  onChanged: (v) => setState(() => _includeBpjsTk = v),
                ),
                const Divider(color: AppColors.borderSubtle),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Potongan Lain',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextButton.icon(
                      onPressed: _addCustomDeductionDialog,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Tambah'),
                    ),
                  ],
                ),
                for (var i = 0; i < _customDeductions.length; i++)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_customDeductions[i].name),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '-${formatRupiah(_customDeductions[i].amount)}',
                          style: const TextStyle(color: AppColors.dangerRed),
                        ),
                        IconButton(
                          onPressed: () =>
                              setState(() => _customDeductions.removeAt(i)),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewStep() {
    final slipData = _buildSlipData();
    final safeEmp = slipData.employee.employeeId.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '-',
    );
    final pdfFileName =
        'slip-gaji-$safeEmp-${slipData.period.year}-${slipData.period.month.toString().padLeft(2, '0')}.pdf';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<SlipTemplateId>(
                  initialValue: _templateId,
                  decoration: const InputDecoration(
                    labelText: 'Template',
                    isDense: true,
                  ),
                  items: SlipTemplateId.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.title, style: const TextStyle(fontSize: 13.5)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(
                    () => _templateId = v ?? SlipTemplateId.formalStandar,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SegmentedButton<SlipOrientation>(
                segments: const [
                  ButtonSegment(
                    value: SlipOrientation.portrait,
                    icon: Icon(Icons.stay_current_portrait, size: 17),
                  ),
                  ButtonSegment(
                    value: SlipOrientation.landscape,
                    icon: Icon(Icons.stay_current_landscape, size: 17),
                  ),
                ],
                selected: {_orientation},
                onSelectionChanged: (s) =>
                    setState(() => _orientation = s.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: PdfPreview(
            pdfFileName: pdfFileName,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            build: (_) => SalarySlipPdfBuilder.buildPdf(
              data: slipData,
              templateId: _templateId,
            ),
          ),
        ),
      ],
    );
  }

  Widget _currencyField(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        prefixText: 'Rp ',
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
