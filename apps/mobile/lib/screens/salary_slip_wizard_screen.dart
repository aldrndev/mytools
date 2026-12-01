import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/payroll_models.dart';
import '../services/company_logo.dart';
import '../services/rust_core_bridge.dart';
import '../services/salary_slip_db.dart';
import '../theme/app_theme.dart';
import '../widgets/salary_slip_preview.dart';
import '../widgets/studio_ui.dart';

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
  static const _stepTitles = [
    'Identitas perusahaan',
    'Data karyawan',
    'Rincian gaji',
  ];
  static const _stepLinks = ['Perusahaan', 'Karyawan', 'Gaji'];

  int _step = 0;
  bool _showFieldErrors = false;
  bool _savingCompany = false;
  final _formScroll = ScrollController();
  String? _editingRecordId;

  // Controllers — Company
  final _companyNameCtrl = TextEditingController();
  final _companyAddressCtrl = TextEditingController();

  String _logoBase64 = '';
  String _logoUrl = '';
  Future<Uint8List?>? _logoPreview;
  String? _logoError;
  bool _isPickingLogo = false;
  int _logoRequest = 0;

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
  bool _previewOpen = false;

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
    _formScroll.dispose();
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
      final saved = await SalarySlipRepository.instance
          .loadSavedCompanyDefaults();
      if (!mounted || _editingRecordId != null) return;
      if (_companyNameCtrl.text.isEmpty && saved.name.isNotEmpty) {
        setState(() {
          _companyNameCtrl.text = saved.name;
          _companyAddressCtrl.text = saved.address;
          if (_logoBase64.isEmpty && _logoUrl.isEmpty) {
            _setCompanyLogo(saved.logoBase64, url: saved.logoUrl);
          }
        });
      }
    } catch (_) {}
  }

  void _hydrateFromSaved(SavedSalarySlip slip) {
    final d = slip.data;
    setState(() {
      _editingRecordId = slip.id;
      _step = 0;
      _showFieldErrors = false;
      _companyNameCtrl.text = d.company.name;
      _companyAddressCtrl.text = d.company.address;
      _logoRequest++;
      _isPickingLogo = false;
      _setCompanyLogo(d.company.logoBase64, url: d.company.logoUrl);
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

  String _intToField(int v) =>
      v <= 0 ? '' : ThousandSeparatorFormatter.formatDigits('$v');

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
      company: _companyInfo,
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
    HapticFeedback.selectionClick();
    widget.onClearEditing?.call();
    setState(() {
      _editingRecordId = null;
      _step = 0;
      _showFieldErrors = false;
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
    final valid = switch (_step) {
      0 => _companyNameCtrl.text.trim().isNotEmpty,
      1 =>
        _empNameCtrl.text.trim().isNotEmpty &&
            _empIdCtrl.text.trim().isNotEmpty,
      _ => _parseInt(_basicSalaryCtrl) > 0,
    };
    if (!valid) {
      setState(() => _showFieldErrors = true);
      if (_formScroll.hasClients) {
        _formScroll.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    }
    return valid;
  }

  String? _requiredError(TextEditingController controller, String message) =>
      _showFieldErrors && controller.text.trim().isEmpty ? message : null;

  void _refreshFieldError(String _) {
    if (_showFieldErrors) setState(() {});
  }

  void _goToStep(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _showFieldErrors = false;
    });
  }

  Future<void> _handleNext() async {
    if (_savingCompany || _isPickingLogo || !_validateCurrentStep()) return;
    final currentStep = _step;

    if (currentStep == 0) {
      FocusScope.of(context).unfocus();
      setState(() => _savingCompany = true);
      try {
        await SalarySlipRepository.instance.saveCompanyDefaults(_companyInfo);
      } on Exception {
        if (mounted) _showSnack('Data perusahaan gagal disimpan. Coba lagi.');
        return;
      } finally {
        if (mounted) setState(() => _savingCompany = false);
      }
    }

    if (!mounted || _step != currentStep) return;
    if (currentStep == 2) {
      FocusScope.of(context).unfocus();
      await _openPreview();
    } else {
      _goToStep(currentStep + 1);
    }
  }

  Future<void> _saveToSqlite() async {
    if (_isSaving) return;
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
      _showSnack('Slip gaji tersimpan.');
      widget.onSavedToHistory?.call();
    } catch (err) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnack('Gagal menyimpan slip gaji: $err');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openPeriodPickerSheet() async {
    final nowYear = DateTime.now().year;
    final years = List.generate(7, (i) => nowYear - 3 + i);
    var tempMonth = _month;
    var tempYear = years.contains(_year) ? _year : nowYear;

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
                  const Text(
                    'Pilih Periode Penggajian',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: years.map((y) {
                        final selected = y == tempYear;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('$y'),
                            selected: selected,
                            selectedColor: AppColors.emeraldPrimary.withValues(
                              alpha: 0.22,
                            ),
                            onSelected: (_) =>
                                setSheetState(() => tempYear = y),
                          ),
                        );
                      }).toList(),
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
                      final active = m == tempMonth;
                      return Material(
                        color: active
                            ? AppColors.emeraldPrimary.withValues(alpha: 0.18)
                            : AppColors.bgElevated,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setSheetState(() => tempMonth = m),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active
                                    ? AppColors.emeraldBright
                                    : AppColors.borderSubtle,
                              ),
                            ),
                            child: Text(
                              kIndonesianMonths[idx],
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: active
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
                    label:
                        'Terapkan ${kIndonesianMonths[tempMonth - 1]} $tempYear',
                    color: AppColors.emeraldPrimary,
                    deepColor: AppColors.emeraldDeep,
                    onPressed: () {
                      setState(() {
                        _month = tempMonth;
                        _year = tempYear;
                      });
                      Navigator.of(ctx).pop();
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

  Future<void> _openPtkpPickerSheet() async {
    final chosen = await showModalBottomSheet<PtkpStatus>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: StudioSheetBody(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'PP 58/2023 • TARIF EFEKTIF RATA-RATA',
                  style: AppTextStyles.eyebrow.copyWith(
                    color: AppColors.emeraldBright,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Pilih Status PTKP Karyawan',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: PtkpStatus.values.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final status = PtkpStatus.values[idx];
                      final selected = status == _ptkp;
                      final cleanDesc = status.label.contains('—')
                          ? status.label.split('—').last.trim()
                          : status.label;
                      return Material(
                        color: selected
                            ? AppColors.emeraldPrimary.withValues(alpha: 0.14)
                            : AppColors.bgElevated,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(ctx).pop(status),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? AppColors.emeraldBright
                                    : AppColors.borderSubtle,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 52,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.bgPrimary,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: AppColors.borderSubtle,
                                    ),
                                  ),
                                  child: Text(
                                    status.code,
                                    style: AppTextStyles.monoLabel.copyWith(
                                      color: selected
                                          ? AppColors.emeraldBright
                                          : AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    cleanDesc,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    size: 20,
                                    color: AppColors.emeraldBright,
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
          ),
        );
      },
    );

    if (chosen != null && mounted) {
      setState(() => _ptkp = chosen);
    }
  }

  void _openTaxBreakdownSheet() {
    final calc = _liveCalculation;
    final d = calc.deductions;

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        return StudioSheetBody(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'RINCIAN KALKULASI PAYROLL',
                style: AppTextStyles.eyebrow.copyWith(
                  color: AppColors.emeraldBright,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Take Home Pay: ${formatRupiah(calc.netSalary)}',
                style: AppTextStyles.tabularFigures.copyWith(
                  fontSize: 19,
                  color: AppColors.emeraldBright,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.bgPrimary,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  children: [
                    _summaryRow(
                      'Penghasilan Bruto (Gross)',
                      formatRupiah(calc.grossSalary),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(),
                    ),
                    _summaryRow(
                      'PPh 21 TER (${_ptkp.code})',
                      '-${formatRupiah(d.pph21)}',
                      valueColor: AppColors.dangerRed,
                    ),
                    if (_includeBpjsKes)
                      _summaryRow(
                        'BPJS Kesehatan Karyawan (1%)',
                        '-${formatRupiah(d.bpjsKesehatanEmployee)}',
                        valueColor: AppColors.dangerRed,
                      ),
                    if (_includeBpjsTk) ...[
                      _summaryRow(
                        'BPJS JHT Karyawan (2%)',
                        '-${formatRupiah(d.bpjsJhtEmployee)}',
                        valueColor: AppColors.dangerRed,
                      ),
                      _summaryRow(
                        'BPJS JP Karyawan (1%)',
                        '-${formatRupiah(d.bpjsJpEmployee)}',
                        valueColor: AppColors.dangerRed,
                      ),
                    ],
                    for (final c in d.customDeductions)
                      _summaryRow(
                        c.name,
                        '-${formatRupiah(c.amount)}',
                        valueColor: AppColors.dangerRed,
                      ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(),
                    ),
                    _summaryRow(
                      'Kontribusi Perusahaan (Non-THP)',
                      formatRupiah(d.totalEmployerContributions),
                      valueColor: AppColors.skyBright,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addCustomDeductionDialog() async {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final item = await showModalBottomSheet<CustomAmountItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StudioSheetBody(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Tambah Potongan Lainnya',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 14),
              StudioField(
                label: 'Nama Potongan',
                controller: nameCtrl,
                hint: 'Contoh: Kasbon / Koperasi / Pinjaman',
              ),
              const SizedBox(height: 12),
              StudioCurrencyField(
                label: 'Nominal Potongan',
                controller: amountCtrl,
                onChanged: (_) {},
              ),
              const SizedBox(height: 18),
              StudioPrimaryButton(
                label: 'Tambahkan Potongan',
                icon: Icons.add_rounded,
                color: AppColors.emeraldPrimary,
                deepColor: AppColors.emeraldDeep,
                onPressed: () {
                  final amt =
                      int.tryParse(
                        amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                      ) ??
                      0;
                  if (nameCtrl.text.trim().isNotEmpty && amt > 0) {
                    Navigator.of(ctx).pop(
                      CustomAmountItem(name: nameCtrl.text.trim(), amount: amt),
                    );
                  }
                },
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
    final nextLabel = switch (_step) {
      0 => _savingCompany ? 'Menyimpan…' : 'Ke data karyawan',
      1 => 'Ke rincian gaji',
      _ => 'Lihat pratinjau',
    };

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(_step),
                  controller: _formScroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildStepHeader(),
                      const SizedBox(height: 20),
                      switch (_step) {
                        0 => _buildCompanyStep(),
                        1 => _buildEmployeeStep(),
                        _ => _buildSalaryStep(_liveCalculation),
                      },
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      TextButton.icon(
                        onPressed: () => _goToStep(_step - 1),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Kembali'),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: StudioPrimaryButton(
                        compact: true,
                        label: nextLabel,
                        icon: Icons.arrow_forward_rounded,
                        color: AppColors.emeraldPrimary,
                        deepColor: AppColors.emeraldDeep,
                        onPressed: _savingCompany || _isPickingLogo
                            ? null
                            : _handleNext,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepHeader() {
    final stage = 'Langkah ${_step + 1} dari 4';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_step == 0)
              Text(stage, style: AppTextStyles.bodySecondary)
            else
              MenuAnchor(
                menuChildren: [
                  for (var index = 0; index < _step; index++)
                    MenuItemButton(
                      onPressed: () => _goToStep(index),
                      child: Text('${index + 1}. ${_stepLinks[index]}'),
                    ),
                ],
                builder: (_, controller, _) => TextButton.icon(
                  onPressed: controller.isOpen
                      ? controller.close
                      : controller.open,
                  label: Text(stage),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.expand_more_rounded, size: 18),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(right: 8),
                    foregroundColor: AppColors.emeraldBright,
                  ),
                ),
              ),
            TextButton.icon(
              onPressed: _savingCompany || _isPickingLogo ? null : _resetForm,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Slip baru'),
            ),
          ],
        ),
        const SizedBox(height: 3),
        LinearProgressIndicator(
          value: (_step + 1) / 4,
          semanticsLabel: 'Progres pembuatan slip gaji',
          minHeight: 3,
          borderRadius: BorderRadius.circular(99),
          color: AppColors.emeraldDeep,
          backgroundColor: AppColors.borderSubtle,
        ),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(_stepTitles[_step], style: AppTextStyles.screenTitle),
        ),
      ],
    );
  }

  CompanyInfo get _companyInfo => CompanyInfo(
    name: _companyNameCtrl.text.trim(),
    address: _companyAddressCtrl.text.trim(),
    logoBase64: _logoBase64,
    logoUrl: _logoUrl,
  );

  void _setCompanyLogo(String value, {String url = ''}) {
    _logoBase64 = value;
    _logoUrl = url;
    _logoPreview = value.isEmpty ? null : CompanyLogo.rasterBytes(value);
    _logoError = null;
  }

  Future<void> _pickLogo() async {
    if (_isPickingLogo || _savingCompany) return;
    final request = ++_logoRequest;
    setState(() {
      _isPickingLogo = true;
      _logoError = null;
    });
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Pilih logo perusahaan',
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg'],
      );
      if (picked == null || !mounted || request != _logoRequest) return;

      final length = await picked.length();
      if (length == null) {
        throw const FormatException('File logo tidak dapat dibaca.');
      }
      if (length > CompanyLogo.maxFileBytes) {
        throw const FormatException(CompanyLogo.sizeError);
      }
      final encoded = await CompanyLogo.encodeFile(await picked.readAsBytes());
      if (mounted && request == _logoRequest) {
        setState(() => _setCompanyLogo(encoded));
      }
    } on FormatException catch (error) {
      if (mounted && request == _logoRequest) {
        setState(() => _logoError = error.message);
      }
    } on Exception {
      if (mounted && request == _logoRequest) {
        setState(
          () => _logoError =
              'Logo tidak dapat dibaca. Coba file PNG atau JPG lain.',
        );
      }
    } finally {
      if (mounted && request == _logoRequest) {
        setState(() => _isPickingLogo = false);
      }
    }
  }

  Widget _buildLogoField() {
    final hasLogo = _logoBase64.isNotEmpty || _logoUrl.isNotEmpty;
    final canEdit = !_isPickingLogo && !_savingCompany;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Logo perusahaan (opsional)',
          style: AppTextStyles.sectionTitle,
        ),
        const SizedBox(height: 6),
        if (hasLogo)
          FutureBuilder<Uint8List?>(
            key: ObjectKey(_logoPreview),
            future: _logoPreview,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Text(
                  'Memuat logo…',
                  style: AppTextStyles.bodySecondary,
                );
              }
              final preview = snapshot.data;
              if (preview == null) {
                return const Text(
                  'Ganti dengan PNG atau JPG agar logo tampil di aplikasi.',
                  style: AppTextStyles.bodySecondary,
                );
              }
              return Container(
                width: 132,
                height: 68,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Image.memory(
                  preview,
                  fit: BoxFit.contain,
                  semanticLabel: 'Pratinjau logo perusahaan',
                ),
              );
            },
          )
        else
          const Text(
            'PNG atau JPG, maksimal 2 MB.',
            style: AppTextStyles.bodySecondary,
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: canEdit ? _pickLogo : null,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: Text(
                _isPickingLogo
                    ? 'Membaca logo…'
                    : hasLogo
                    ? 'Ganti logo'
                    : 'Pilih logo',
              ),
            ),
            if (hasLogo)
              TextButton(
                onPressed: canEdit
                    ? () => setState(() => _setCompanyLogo(''))
                    : null,
                child: const Text('Hapus logo'),
              ),
          ],
        ),
        if (_logoError case final message?)
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: const TextStyle(color: AppColors.dangerRed),
            ),
          ),
      ],
    );
  }

  Widget _buildCompanyStep() {
    return StudioSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioField(
            label: 'Nama perusahaan *',
            controller: _companyNameCtrl,
            hint: 'Contoh: PT Maju Bersama',
            textCapitalization: TextCapitalization.words,
            onChanged: _refreshFieldError,
            errorText: _requiredError(
              _companyNameCtrl,
              'Masukkan nama perusahaan.',
            ),
          ),
          const SizedBox(height: 18),
          StudioField(
            label: 'Alamat perusahaan (opsional)',
            controller: _companyAddressCtrl,
            hint: 'Jalan dan kota',
            maxLines: 2,
          ),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 14),
          _buildLogoField(),
        ],
      ),
    );
  }

  Widget _buildEmployeeStep() {
    final cleanPtkpDesc = _ptkp.label.split('—').last.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StudioField(
                label: 'Nama karyawan *',
                controller: _empNameCtrl,
                hint: 'Nama lengkap',
                textCapitalization: TextCapitalization.words,
                onChanged: _refreshFieldError,
                errorText: _requiredError(
                  _empNameCtrl,
                  'Masukkan nama karyawan.',
                ),
              ),
              const SizedBox(height: 16),
              StudioField(
                label: 'NIK atau ID karyawan *',
                controller: _empIdCtrl,
                hint: 'Contoh: EMP-014',
                onChanged: _refreshFieldError,
                errorText: _requiredError(
                  _empIdCtrl,
                  'Masukkan NIK atau ID karyawan.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        StudioSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Periode dan pajak',
                style: AppTextStyles.sectionTitle,
              ),
              const SizedBox(height: 14),
              _responsiveFields([
                StudioSelectorField(
                  label: 'Periode penggajian',
                  valueText:
                      '${kIndonesianMonths[(_month - 1).clamp(0, 11)]} $_year',
                  onTap: _openPeriodPickerSheet,
                ),
                StudioSelectorField(
                  label: 'Status PTKP',
                  badgeText: _ptkp.code,
                  valueText: cleanPtkpDesc,
                  onTap: _openPtkpPickerSheet,
                ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _WizardDetails(
          title: 'Rincian tambahan',
          description: 'Jabatan, departemen, dan rekening',
          children: [
            _responsiveFields([
              StudioField(label: 'Jabatan', controller: _empPositionCtrl),
              StudioField(label: 'Departemen', controller: _empDeptCtrl),
              StudioField(label: 'Bank penerima', controller: _empBankNameCtrl),
              StudioField(
                label: 'Nomor rekening',
                controller: _empBankAccountCtrl,
                keyboardType: TextInputType.number,
              ),
            ]),
          ],
        ),
      ],
    );
  }

  Widget _responsiveFields(List<Widget> children) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 14.0;
        final twoColumns =
            constraints.maxWidth >= 480 &&
            MediaQuery.textScalerOf(context).scale(14) < 18;
        final fieldWidth = twoColumns
            ? (constraints.maxWidth - gap) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: gap,
          runSpacing: 16,
          children: [
            for (final child in children)
              SizedBox(width: fieldWidth, child: child),
          ],
        );
      },
    );
  }

  Widget _buildSalaryStep(PayrollCalculationResult calc) {
    final d = calc.deductions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioSurfaceCard(
          child: StudioCurrencyField(
            label: 'Gaji pokok *',
            controller: _basicSalaryCtrl,
            emphasized: true,
            onChanged: (_) => setState(() {}),
            errorText: _showFieldErrors && _parseInt(_basicSalaryCtrl) <= 0
                ? 'Masukkan gaji pokok lebih dari Rp 0.'
                : null,
          ),
        ),
        const SizedBox(height: 14),
        if (_parseInt(_basicSalaryCtrl) > 0) ...[
          StudioSurfaceCard(
            borderColor: AppColors.emeraldPrimary.withValues(alpha: 0.28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Perkiraan gaji bersih',
                  style: AppTextStyles.bodySecondary,
                ),
                const SizedBox(height: 4),
                Text(
                  formatRupiah(calc.netSalary),
                  style: AppTextStyles.tabularFigures.copyWith(
                    color: AppColors.emeraldBright,
                    fontSize: 27,
                  ),
                ),
                TextButton(
                  onPressed: _openTaxBreakdownSheet,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: AppColors.emeraldBright,
                  ),
                  child: const Text('Lihat rincian'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        _WizardDetails(
          title: 'Pendapatan tambahan',
          description: 'Tunjangan, lembur, bonus, dan THR',
          children: [
            _responsiveFields([
              StudioCurrencyField(
                label: 'Tunjangan jabatan',
                controller: _posAllowCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'Tunjangan transport',
                controller: _transAllowCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'Tunjangan makan',
                controller: _mealAllowCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'Tunjangan tempat tinggal',
                controller: _housingAllowCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'Tunjangan komunikasi',
                controller: _commAllowCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'Upah lembur',
                controller: _overtimeCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'Bonus kinerja',
                controller: _bonusCtrl,
                onChanged: (_) => setState(() {}),
              ),
              StudioCurrencyField(
                label: 'THR',
                controller: _thrCtrl,
                onChanged: (_) => setState(() {}),
              ),
            ]),
          ],
        ),
        const SizedBox(height: 12),
        _WizardDetails(
          title: 'Potongan',
          description: 'BPJS dan potongan tambahan',
          children: [
            _DeductionToggleTile(
              title: 'BPJS Kesehatan (1% Karyawan)',
              subtitle: 'Batas upah maks. Rp 12.000.000',
              deductionText: _includeBpjsKes
                  ? '-${formatRupiah(d.bpjsKesehatanEmployee)}'
                  : 'Nonaktif',
              value: _includeBpjsKes,
              onChanged: (v) => setState(() => _includeBpjsKes = v),
            ),
            const SizedBox(height: 8),
            _DeductionToggleTile(
              title: 'BPJS Ketenagakerjaan (JHT 2% + JP 1%)',
              subtitle: 'Otomatis sesuai plafon upah JP berlaku',
              deductionText: _includeBpjsTk
                  ? '-${formatRupiah(d.bpjsJhtEmployee + d.bpjsJpEmployee)}'
                  : 'Nonaktif',
              value: _includeBpjsTk,
              onChanged: (v) => setState(() => _includeBpjsTk = v),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(),
            ),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Potongan tambahan',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StudioActionPill(
                  icon: Icons.add_rounded,
                  label: 'Tambah',
                  accentColor: AppColors.emeraldBright,
                  onTap: _addCustomDeductionDialog,
                ),
              ],
            ),
            if (_customDeductions.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (var i = 0; i < _customDeductions.length; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: AppColors.bgElevated,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _customDeductions[i].name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        '-${formatRupiah(_customDeductions[i].amount)}',
                        style: AppTextStyles.tabularFigures.copyWith(
                          fontSize: 13,
                          color: AppColors.dangerRed,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus potongan',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            setState(() => _customDeductions.removeAt(i)),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _openPreview() async {
    if (_previewOpen) return;
    _previewOpen = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => StatefulBuilder(
            builder: (previewContext, refreshPreview) => _buildPreviewPage(
              context: previewContext,
              onConfigure: () async {
                final changed = await _showPreviewOptions(previewContext);
                if (changed && previewContext.mounted) {
                  refreshPreview(() {});
                }
              },
              onSave: () async {
                final saving = _saveToSqlite();
                refreshPreview(() {});
                await saving;
                if (previewContext.mounted) refreshPreview(() {});
              },
            ),
          ),
        ),
      );
    } finally {
      _previewOpen = false;
    }
  }

  Widget _buildPreviewPage({
    required BuildContext context,
    required VoidCallback onConfigure,
    required VoidCallback onSave,
  }) {
    final orientation = _orientation == SlipOrientation.portrait
        ? 'Tegak'
        : 'Mendatar';

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        body: StudioAmbientCanvas(
          accentColor: AppColors.emeraldPrimary,
          child: SafeArea(
            minimum: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: _isSaving
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('Kembali'),
                        ),
                        TextButton.icon(
                          onPressed: _isSaving ? null : onConfigure,
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Atur tampilan'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      header: true,
                      child: const Text(
                        'Pratinjau slip gaji',
                        style: AppTextStyles.screenTitle,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_templateId.title} · $orientation',
                      style: AppTextStyles.bodySecondary,
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: SalarySlipPreview(
                        data: _buildSlipData(),
                        templateId: _templateId,
                        primaryAction: StudioPrimaryButton(
                          compact: true,
                          label: _isSaving
                              ? 'Menyimpan…'
                              : _editingRecordId != null
                              ? 'Perbarui slip'
                              : 'Simpan ke riwayat',
                          icon: Icons.inventory_2_outlined,
                          color: AppColors.emeraldPrimary,
                          deepColor: AppColors.emeraldDeep,
                          onPressed: _isSaving ? null : onSave,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _showPreviewOptions(BuildContext context) async {
    var template = _templateId;
    var orientation = _orientation;
    final options =
        await showModalBottomSheet<(SlipTemplateId, SlipOrientation)>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (sheetContext) => StatefulBuilder(
            builder: (_, updateOptions) => StudioSheetBody(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Atur tampilan PDF',
                      style: AppTextStyles.screenTitle,
                    ),
                    const SizedBox(height: 20),
                    const Text('Templat', style: AppTextStyles.sectionTitle),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final option in SlipTemplateId.values)
                          ChoiceChip(
                            label: Text(option.title),
                            selected: template == option,
                            onSelected: (_) =>
                                updateOptions(() => template = option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Orientasi', style: AppTextStyles.sectionTitle),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final option in SlipOrientation.values)
                          ChoiceChip(
                            label: Text(
                              option == SlipOrientation.portrait
                                  ? 'Tegak'
                                  : 'Mendatar',
                            ),
                            selected: orientation == option,
                            onSelected: (_) =>
                                updateOptions(() => orientation = option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    StudioPrimaryButton(
                      label: 'Terapkan',
                      color: AppColors.emeraldPrimary,
                      deepColor: AppColors.emeraldDeep,
                      onPressed: () =>
                          Navigator.of(sheetContext)
                              .pop((template, orientation)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    if (!mounted || options == null) return false;
    setState(() {
      _templateId = options.$1;
      _orientation = options.$2;
    });
    return true;
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            value,
            style: AppTextStyles.tabularFigures.copyWith(
              fontSize: 13,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WizardDetails extends StatelessWidget {
  const _WizardDetails({
    required this.title,
    required this.description,
    required this.children,
  });

  final String title;
  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.borderSubtle),
    );
    return ExpansionTile(
      maintainState: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      backgroundColor: AppColors.bgSurface,
      collapsedBackgroundColor: AppColors.bgSurface,
      shape: shape,
      collapsedShape: shape,
      title: Text(title, style: AppTextStyles.sectionTitle),
      subtitle: Text(description, style: AppTextStyles.bodySecondary),
      children: children,
    );
  }
}

class _DeductionToggleTile extends StatelessWidget {
  const _DeductionToggleTile({
    required this.title,
    required this.subtitle,
    required this.deductionText,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final String deductionText;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: value
              ? AppColors.emeraldPrimary.withValues(alpha: 0.3)
              : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$subtitle • $deductionText',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: value
                        ? AppColors.textSecondary
                        : AppColors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: AppColors.emeraldPrimary,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}
