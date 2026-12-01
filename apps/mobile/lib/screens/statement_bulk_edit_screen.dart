import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/rust_core_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/studio_ui.dart';

typedef StatementBulkEditSettings = ({
  int groupId,
  String openingBalance,
  String debitMultiplier,
  String creditMultiplier,
  List<StatementIncomeSetting> incomes,
});

typedef StatementIncomeSetting = ({
  int rowId,
  StatementIncomeKind kind,
  String amount,
});

enum StatementIncomeKind {
  adsense('AdSense / YouTube'),
  salary('Gaji');

  const StatementIncomeKind(this.label);
  final String label;
}

typedef _DebitCandidate = ({int id, String title, String description});
typedef _StatementGroup = ({
  int id,
  String currency,
  String label,
  int firstPage,
});

final _openingAmount = RegExp(r'^(-?)([0-9]{1,12})(?:[,.]([0-9]{1,2}))?$');
final _thousandBoundaries = RegExp(r'\B(?=(\d{3})+(?!\d))');
const _openingHint =
    'Ketik tanpa pemisah ribuan, misalnya 1500000 atau 4085,99.';

String? _displayAmount(String input, String currency) {
  final match = _openingAmount.firstMatch(input.trim());
  if (match == null) return null;
  final prefix = currency == 'IDR' ? 'Rp' : '$currency ';
  final group = currency == 'USD' ? ',' : '.';
  final decimal = currency == 'USD' ? '.' : ',';
  final whole = match
      .group(2)
      .toString()
      .replaceFirst(RegExp(r'^0+(?=[0-9])'), '')
      .replaceAllMapped(_thousandBoundaries, (_) => group);
  final fraction = (match.group(3) ?? '').padRight(2, '0');
  return '$prefix${match.group(1)}$whole$decimal$fraction';
}

_StatementGroup _readGroup(Map<String, Object?> group) {
  final currency = group['currency'] as String;
  final firstPage = group['firstPage'] as int;
  final suffix = group['accountSuffix'] as String?;
  final parts = [
    group['bank'] as String?,
    currency,
    group['period'] as String?,
    if (suffix != null) '••$suffix',
    'Hal. $firstPage',
  ].whereType<String>();
  return (
    id: group['id'] as int,
    currency: currency,
    label: parts.join(' · '),
    firstPage: firstPage,
  );
}

class _IncomeDraft {
  _IncomeDraft([StatementIncomeSetting? setting])
    : rowId = setting?.rowId,
      kind = setting?.kind,
      amount = TextEditingController(text: setting?.amount);

  int? rowId;
  StatementIncomeKind? kind;
  final TextEditingController amount;
}

typedef StatementBulkEditResult = ({
  Uint8List bytes,
  StatementBulkEditSettings settings,
  int? firstPage,
});

class StatementBulkEditScreen extends StatefulWidget {
  const StatementBulkEditScreen({
    super.key,
    required this.bytes,
    this.settings,
    this.password,
  });

  final Uint8List bytes;
  final StatementBulkEditSettings? settings;
  final String? password;

  @override
  State<StatementBulkEditScreen> createState() =>
      _StatementBulkEditScreenState();
}

class _StatementBulkEditScreenState extends State<StatementBulkEditScreen> {
  late final _opening = TextEditingController(
    text: widget.settings?.openingBalance,
  );
  late final _debit = TextEditingController(
    text: widget.settings?.debitMultiplier ?? '1',
  );
  late final _credit = TextEditingController(
    text: widget.settings?.creditMultiplier ?? '1',
  );
  late final _incomes = [
    for (final setting
        in widget.settings?.incomes ?? <StatementIncomeSetting>[])
      _IncomeDraft(setting),
  ];

  Map<String, Object?>? _source;
  List<_StatementGroup> _groups = [];
  late int? _selectedGroup = widget.settings?.groupId;
  List<_DebitCandidate> _candidates = [];
  String? _error;
  bool _busy = true;

  _StatementGroup? get _group =>
      _groups.where((group) => group.id == _selectedGroup).firstOrNull;

  @override
  void initState() {
    super.initState();
    _read(_selectedGroup);
  }

  @override
  void dispose() {
    _opening.dispose();
    _debit.dispose();
    _credit.dispose();
    for (final income in _incomes) {
      income.amount.dispose();
    }
    super.dispose();
  }

  Future<void> _read(int? groupId) async {
    try {
      final source = await RustCoreBridge.previewStatementAsync(
        widget.bytes,
        password: widget.password,
        options: groupId == null ? null : {'groupId': groupId},
      );
      if (!mounted) return;
      final groups = (source['groups'] as List)
          .cast<Map<String, Object?>>()
          .map(_readGroup)
          .toList();
      final selected =
          groupId ?? (groups.length == 1 ? groups.single.id : null);
      final currency =
          groups.where((group) => group.id == selected).firstOrNull?.currency ??
          'IDR';
      if (_opening.text.isEmpty && selected != null) {
        _opening.text = (source['originalOpening'] as String).replaceAll(
          '.',
          '',
        );
      }
      final rows = (source['rows'] as List).cast<Map<String, Object?>>();
      setState(() {
        _groups = groups;
        _selectedGroup = selected;
        _source = selected == null ? null : source;
        // MVP: the shared engine returns no income candidates unless enabled for development.
        _candidates = [
          for (final row in rows)
            if (row['canConvertToIncome'] == true)
              (
                id: row['id'] as int,
                title:
                    "${row['date']} · Hal. ${row['page']} · ${_displayAmount((row['originalDebit'] as String).replaceAll('.', ''), currency)}",
                description: row['description'] as String,
              ),
        ];
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickGroup() async {
    if (_busy) return;
    final id = await _choose(
      'Rekening, periode, dan mata uang',
      _selectedGroup,
      [
        for (final group in _groups)
          (value: group.id, label: group.label, details: null),
      ],
    );
    if (!mounted || id == null || id == _selectedGroup) return;
    final previousIncomes = _incomes.toList();
    setState(() {
      _selectedGroup = id;
      _source = null;
      _candidates = [];
      _busy = true;
      _error = null;
      _opening.clear();
      _debit.text = '1';
      _credit.text = '1';
      _incomes.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final income in previousIncomes) {
        income.amount.dispose();
      }
    });
    await _read(id);
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _preview() async {
    final group = _group;
    if (_busy || group == null) return;
    FocusScope.of(context).unfocus();
    if (_displayAmount(_opening.text, group.currency) == null) {
      setState(() => _error = _openingHint);
      return;
    }
    final incomes = <StatementIncomeSetting>[];
    for (final income in _candidates.isNotEmpty ? _incomes : <_IncomeDraft>[]) {
      final rowId = income.rowId;
      final kind = income.kind;
      final amount = income.amount.text;
      if (rowId == null || kind == null || amount.trim().isEmpty) {
        setState(
          () => _error = 'Pilih jenis penghasilan dan baris debit, lalu isi nominal final.',
        );
        return;
      }
      incomes.add((rowId: rowId, kind: kind, amount: amount));
    }
    final settings = (
      groupId: group.id,
      openingBalance: _opening.text,
      debitMultiplier: _debit.text,
      creditMultiplier: _credit.text,
      incomes: List<StatementIncomeSetting>.unmodifiable(incomes),
    );
    final debit = int.tryParse(settings.debitMultiplier.trim());
    final credit = int.tryParse(settings.creditMultiplier.trim());
    if (settings.openingBalance.trim().isEmpty ||
        debit == null ||
        debit < 0 ||
        credit == null ||
        credit < 0) {
      setState(
        () => _error = 'Isi saldo awal dan pengali debit serta kredit dengan bilangan bulat mulai dari 0.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await RustCoreBridge.exportStatementAsync(
        widget.bytes,
        password: widget.password,
        options: {
          'groupId': settings.groupId,
          'openingBalance': settings.openingBalance,
          'debitMultiplier': debit,
          'creditMultiplier': credit,
          if (incomes.isNotEmpty)
            'incomes': [
              for (final income in incomes)
                {
                  'rowId': income.rowId,
                  'kind': income.kind.name,
                  'amount': income.amount,
                },
            ],
        },
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(context).pop<StatementBulkEditResult>((
        bytes: bytes,
        settings: settings,
        firstPage: _groups.length > 1 ? group.firstPage : null,
      ));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _busy = false;
      });
    }
  }

  Future<T?> _choose<T>(
    String title,
    T? selected,
    List<({T value, String label, String? details})> options,
  ) {
    FocusScope.of(context).unfocus();
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * .65,
        ),
        child: StudioSheetBody(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTextStyles.sectionTitle),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final option = options[index];
                    return ListTile(
                      title: Text(option.label),
                      subtitle: option.details == null
                          ? null
                          : Text(option.details!),
                      selected: option.value == selected,
                      trailing: option.value == selected
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(option.value),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _incomeCard(_IncomeDraft income) {
    final row = _candidates.where((row) => row.id == income.rowId).firstOrNull;
    return StudioSurfaceCard(
      key: ObjectKey(income),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioSelectorField(
            label: 'Jenis penghasilan',
            valueText: income.kind?.label ?? 'Pilih jenis',
            onTap: () async {
              final kind = await _choose('Jenis penghasilan', income.kind, [
                for (final kind in StatementIncomeKind.values)
                  (value: kind, label: kind.label, details: null),
              ]);
              if (!mounted || kind == null) return;
              setState(() {
                income.kind = kind;
                _error = null;
              });
            },
          ),
          const SizedBox(height: 12),
          StudioSelectorField(
            label: 'Baris debit',
            valueText: row?.description ?? 'Pilih baris debit',
            onTap: () async {
              final taken = {
                for (final entry in _incomes)
                  if (entry != income) entry.rowId,
              };
              final rowId = await _choose('Pilih baris debit', income.rowId, [
                for (final row in _candidates)
                  if (!taken.contains(row.id))
                    (value: row.id, label: row.title, details: row.description),
              ]);
              if (!mounted || rowId == null) return;
              setState(() {
                income.rowId = rowId;
                _error = null;
              });
            },
          ),
          const SizedBox(height: 12),
          StudioField(
            label: 'Nominal final (Rp)',
            controller: income.amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _clearError,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Hapus penghasilan'),
              onPressed: () {
                FocusScope.of(context).unfocus();
                setState(() {
                  _incomes.remove(income);
                  _error = null;
                });
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => income.amount.dispose(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(Map<String, Object?> source, String currency) {
    final opening = _displayAmount(
      (source['originalOpening'] as String).replaceAll('.', ''),
      currency,
    );
    final closing = _displayAmount(
      (source['originalClosing'] as String).replaceAll('.', ''),
      currency,
    );
    return StudioSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${(source['rows'] as List).length} transaksi terdeteksi.',
            style: AppTextStyles.sectionTitle,
          ),
          const SizedBox(height: 5),
          Text(
            'Saldo awal $opening · Saldo akhir $closing',
            style: AppTextStyles.bodySecondary,
          ),
          const SizedBox(height: 18),
          IgnorePointer(
            ignoring: _busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StudioField(
                  label: 'Saldo awal baru ($currency)',
                  controller: _opening,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  onChanged: _clearError,
                ),
                const SizedBox(height: 5),
                ValueListenableBuilder(
                  valueListenable: _opening,
                  builder: (_, value, _) => Text(
                    _displayAmount(value.text, currency) ?? _openingHint,
                    style: AppTextStyles.bodySecondary,
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final debitField = StudioField(
                      label: 'Pengali debit',
                      controller: _debit,
                      keyboardType: TextInputType.number,
                      onChanged: _clearError,
                    );
                    final creditField = StudioField(
                      label: 'Pengali kredit',
                      controller: _credit,
                      keyboardType: TextInputType.number,
                      onChanged: _clearError,
                    );
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final field in [debitField, creditField])
                          SizedBox(
                            width: constraints.maxWidth < 240
                                ? constraints.maxWidth
                                : (constraints.maxWidth - 12) / 2,
                            child: field,
                          ),
                      ],
                    );
                  },
                ),
                if (_candidates.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Penghasilan (opsional)',
                          style: AppTextStyles.sectionTitle,
                        ),
                        if (_incomes.length < _candidates.length)
                          TextButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Tambah penghasilan'),
                            onPressed: () => setState(() {
                              _incomes.add(_IncomeDraft());
                              _error = null;
                            }),
                          ),
                      ],
                    ),
                  ),
                  for (final income in _incomes)
                    Padding(
                      key: ObjectKey(income),
                      padding: const EdgeInsets.only(top: 10),
                      child: _incomeCard(income),
                    ),
                ],
              ],
            ),
          ),
          if (_error case final String error) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: const TextStyle(color: AppColors.dangerRed),
              ),
            ),
          ],
          const SizedBox(height: 18),
          StudioPrimaryButton(
            label: _busy ? 'Menyiapkan PDF…' : 'Pratinjau di PDF',
            icon: Icons.picture_as_pdf_outlined,
            onPressed: _busy ? null : _preview,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    final group = _group;
    final readError = source == null ? _error : null;
    return Scaffold(
      body: StudioAmbientCanvas(
        accentColor: AppColors.skyPrimary,
        child: Column(
          children: [
            StudioScreenHeader(
              title: 'Edit transaksi otomatis',
              actions: [
                StudioActionPill(
                  icon: Icons.arrow_back_rounded,
                  label: 'Kembali',
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                      if (_groups.length > 1) ...[
                        StudioSurfaceCard(
                          child: StudioSelectorField(
                            label: 'Rekening, periode, dan mata uang',
                            valueText: group?.label ?? 'Pilih kelompok',
                            onTap: _pickGroup,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (source != null && group != null)
                        _buildControls(source, group.currency),
                      if (_busy && source == null)
                        const StudioSurfaceCard(
                          child: Text('Memeriksa tabel dan saldo asli…'),
                        ),
                      if (readError case final String error) ...[
                        const SizedBox(height: 12),
                        Semantics(
                          liveRegion: true,
                          child: StudioSurfaceCard(
                            borderColor: AppColors.dangerRed,
                            child: Text(
                              error,
                              style: const TextStyle(
                                color: AppColors.dangerRed,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
