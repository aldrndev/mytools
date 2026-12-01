import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/pdf_models.dart';
import '../services/rust_core_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/document_upload_card.dart';
import '../widgets/studio_ui.dart';
import 'pdf_editor_screen.dart';

enum TaxDocumentKind { spt, a1 }

const _maxFileSize = 50 * 1024 * 1024;

class TaxDocumentScreen extends StatefulWidget {
  const TaxDocumentScreen({super.key, required this.kind});

  final TaxDocumentKind kind;

  @override
  State<TaxDocumentScreen> createState() => _TaxDocumentScreenState();
}

class _TaxDocumentScreenState extends State<TaxDocumentScreen> {
  final _income = TextEditingController();
  final _otherIncome = TextEditingController();
  final _foreignIncome = TextEditingController();
  final _foreignCredit = TextEditingController();
  final _originalForeignCredit = TextEditingController();
  final _assets = TextEditingController();
  final _debt = TextEditingController();
  final _rupiah = NumberFormat.decimalPattern('id_ID');
  String? _sourceOtherIncome;
  String? _sourceForeignIncome;
  int? _sourceTaxCredit;
  bool _extraIncomeOpen = false;
  String? _originalAssets;
  String? _originalDebt;
  bool _yearEndOpen = false;
  Uint8List? _source;
  String? _sourceName;
  String? _form;
  String? _autoError;
  ExtractedPdfDocumentModel? _manualDocument;
  String? _error;
  bool _busy = false;
  ({Uint8List pdf, int? taxPayable})? _preview;
  int _revision = 0;
  int _sourceRevision = 0;

  bool get _isSpt => widget.kind == TaxDocumentKind.spt;
  String get _title => _isSpt ? 'SPT Tahunan' : 'Bukti Potong A1';
  String get _filename => 'edited-${_sourceName ?? 'dokumen.pdf'}';

  @override
  void dispose() {
    _income.dispose();
    _otherIncome.dispose();
    _foreignIncome.dispose();
    _foreignCredit.dispose();
    _originalForeignCredit.dispose();
    _assets.dispose();
    _debt.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (file == null || !mounted) return;
      if ((await file.length() ?? 0) > _maxFileSize) {
        throw const RustPdfCoreException('Ukuran PDF maksimal 50 MB.');
      }
      final bytes = await file.readAsBytes();
      Map<String, Object?>? data;
      String? autoError;
      ExtractedPdfDocumentModel? manualDocument;
      try {
        data = await RustCoreBridge.inspectTaxPdf(bytes, widget.kind.name);
      } on RustPdfCoreException catch (error) {
        autoError = error.message;
        manualDocument = await _readManualDocument(bytes);
      }
      if (!mounted) return;
      setState(() {
        _source = bytes;
        _sourceRevision++;
        _sourceName = file.name;
        _autoError = autoError;
        _manualDocument = manualDocument;
        _form = data?['form']?.toString();
        _income.text = data?['income']?.toString() ?? '';
        _sourceOtherIncome = data?['otherIncome']?.toString();
        _sourceForeignIncome = data?['foreignIncome']?.toString();
        _sourceTaxCredit = data?['taxCredit'] as int?;
        _otherIncome.text = _sourceOtherIncome ?? '';
        _foreignIncome.text = _sourceForeignIncome ?? '';
        _foreignCredit.clear();
        _originalForeignCredit.clear();
        _extraIncomeOpen = false;
        _originalAssets = data?['assets']?.toString();
        _originalDebt = data?['debt']?.toString();
        _assets.text = _originalAssets ?? '';
        _debt.text = _originalDebt ?? '';
        _yearEndOpen = false;
      });
    } on RustPdfCoreException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'PDF gagal dibaca. Pilih PDF digital yang dapat dibuka.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<ExtractedPdfDocumentModel> _readManualDocument(Uint8List bytes) async {
    final doc = await RustCoreBridge.extractDocumentAsync(bytes);
    if (!doc.pages.any(
      (page) => page.textItems.any((item) => item.text.trim().isNotEmpty),
    )) {
      throw const RustPdfCoreException(
        'PDF ini tidak memiliki teks yang bisa diedit. Pilih PDF digital.',
      );
    }
    return doc;
  }

  Future<void> _openManual() async {
    final preview = _preview;
    final bytes = preview?.pdf ?? _source;
    if (bytes == null || _busy) return;
    final filename = preview == null
        ? (_sourceName ?? 'dokumen.pdf')
        : _filename;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final document = _manualDocument ?? await _readManualDocument(bytes);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: PdfEditorScreen(
              initialDocument: (
                bytes: bytes,
                filename: filename,
                document: document,
              ),
            ),
          ),
        ),
      );
    } on RustPdfCoreException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal membuka editor manual.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _calculate() async {
    final bytes = _source;
    if (bytes == null || _busy || _autoError != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pdf = await RustCoreBridge.editTaxPdf(
        bytes,
        kind: widget.kind.name,
        income: _income.text,
        assets: _isSpt && _assets.text != _originalAssets ? _assets.text : null,
        debt: _isSpt && _debt.text != _originalDebt ? _debt.text : null,
        otherIncome: _otherIncome.text != _sourceOtherIncome
            ? _otherIncome.text
            : null,
        foreignIncome: _foreignIncome.text != _sourceForeignIncome
            ? _foreignIncome.text
            : null,
        foreignCredit: _foreignCredit.text,
        originalForeignCredit: _originalForeignCredit.text,
      );
      final taxPayable = _isSpt
          ? (await RustCoreBridge.inspectTaxPdf(
                  pdf,
                  widget.kind.name,
                ))['taxPayable']
                as int?
          : null;
      if (mounted) {
        setState(() {
          _preview = (pdf: pdf, taxPayable: taxPayable);
          _revision++;
        });
      }
    } on RustPdfCoreException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal membuat pratinjau PDF.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final bytes = _preview?.pdf;
    if (bytes == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await FilePicker.saveFile(
        fileName: _filename,
        bytes: bytes,
        mimeType: 'application/pdf',
        dialogTitle: 'Simpan PDF',
      );
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('PDF disimpan.')));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal menyimpan PDF.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _amountField(
    TextEditingController controller,
    String label,
    String emptyHint,
  ) {
    final value = int.tryParse(controller.text);
    return TextField(
      controller: controller,
      enabled: !_busy,
      keyboardType: TextInputType.number,
      inputFormatters: [
        TextInputFormatter.withFunction(
          (old, next) => RegExp(r'^\d*$').hasMatch(next.text) ? next : old,
        ),
        LengthLimitingTextInputFormatter(16),
      ],
      decoration: InputDecoration(
        labelText: label,
        helperText: value == null ? emptyHint : 'Rp${_rupiah.format(value)}',
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _additionalIncomeFields() {
    final creditAvailable =
        _sourceForeignIncome != null && _sourceTaxCredit != null;
    final hasExistingCredit =
        creditAvailable &&
        (int.tryParse(_sourceForeignIncome ?? '') ?? 0) > 0 &&
        (_sourceTaxCredit ?? 0) > 0;
    return ExpansionTile(
      key: ValueKey('income-$_sourceRevision'),
      initiallyExpanded: _extraIncomeOpen,
      onExpansionChanged: (open) => _extraIncomeOpen = open,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: const Text('Penghasilan lainnya'),
      children: [
        if (_sourceOtherIncome != null)
          _amountField(
            _otherIncome,
            'Penghasilan neto dalam negeri lainnya',
            'Kosongkan untuk memakai nilai di PDF.',
          ),
        if (_sourceForeignIncome != null) ...[
          const SizedBox(height: 12),
          _amountField(
            _foreignIncome,
            'Penghasilan neto luar negeri',
            'Kosongkan untuk memakai nilai di PDF.',
          ),
        ],
        if (creditAvailable) ...[
          const SizedBox(height: 12),
          _amountField(
            _foreignCredit,
            'Pajak luar negeri yang boleh dikreditkan',
            'Opsional. Isi kredit PPh 24 dalam rupiah.',
          ),
        ],
        if (hasExistingCredit) ...[
          const SizedBox(height: 12),
          _amountField(
            _originalForeignCredit,
            'Kredit PPh 24 yang sudah tercantum',
            'Isi 0 jika PDF belum memuat PPh 24.',
          ),
        ],
      ],
    );
  }

  Widget _buildUpload() => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: DocumentUploadCard(
          title: _isSpt ? 'Unggah SPT Induk' : 'Unggah bukti potong',
          description: _isSpt
              ? 'Pilih PDF SPT Tahunan Orang Pribadi yang diunduh dari Coretax.'
              : 'Pilih PDF bukti potong 1721-A1 atau BPA1.',
          isBusy: _busy,
          onPick: _pick,
        ),
      ),
    ),
  );

  Widget _buildForm() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
    children: [
      StudioSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.description_outlined,
                  color: AppColors.skyBright,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _sourceName ?? '',
                        style: AppTextStyles.sectionTitle,
                      ),
                      Text(_form ?? _title, style: AppTextStyles.bodySecondary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Ganti PDF sumber'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _openManual,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit manual'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (_autoError case final error?)
        Text(
          'Edit otomatis tidak tersedia. $error',
          style: AppTextStyles.bodySecondary,
        )
      else
        StudioSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Edit otomatis', style: AppTextStyles.sectionTitle),
              const SizedBox(height: 12),
              _amountField(
                _income,
                _isSpt
                    ? 'Penghasilan neto pekerjaan setahun'
                    : 'Penghasilan bruto setahun',
                'Masukkan nominal rupiah tanpa titik atau koma.',
              ),
              if (_sourceOtherIncome != null || _sourceForeignIncome != null)
                _additionalIncomeFields(),
              if (_isSpt &&
                  (_originalAssets != null || _originalDebt != null)) ...[
                const SizedBox(height: 8),
                ExpansionTile(
                  key: ValueKey(_sourceRevision),
                  initiallyExpanded: _yearEndOpen,
                  onExpansionChanged: (open) => _yearEndOpen = open,
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  title: const Text('Harta & utang akhir tahun'),
                  children: [
                    if (_originalAssets != null)
                      _amountField(
                        _assets,
                        'Total harta akhir tahun',
                        'Kosongkan untuk memakai nilai di PDF.',
                      ),
                    if (_originalAssets != null && _originalDebt != null)
                      const SizedBox(height: 12),
                    if (_originalDebt != null)
                      _amountField(
                        _debt,
                        'Total utang akhir tahun',
                        'Kosongkan untuk memakai nilai di PDF.',
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              StudioPrimaryButton(
                label: 'Pratinjau di PDF',
                onPressed: !_busy && _income.text.isNotEmpty
                    ? _calculate
                    : null,
              ),
            ],
          ),
        ),
    ],
  );

  Widget _buildPreview(Uint8List pdf, int? taxPayable) => Column(
    children: [
      StudioSurfaceCard(
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _preview = null;
                      _error = null;
                    }),
              icon: const Icon(Icons.edit_outlined),
              label: Text(_isSpt ? 'Ubah isian' : 'Ubah penghasilan'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _openManual,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit manual'),
            ),
            StudioPrimaryButton(
              label: 'Simpan PDF',
              icon: Icons.save_alt_rounded,
              onPressed: _busy ? null : _save,
            ),
          ],
        ),
      ),
      if (taxPayable != null)
        StudioSurfaceCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Text('PPh terutang', style: AppTextStyles.bodySecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Rp${_rupiah.format(taxPayable)}',
                  textAlign: TextAlign.end,
                  style: AppTextStyles.sectionTitle,
                ),
              ),
            ],
          ),
        ),
      Expanded(child: PdfViewer.data(pdf, sourceName: '$_filename-$_revision')),
    ],
  );

  Widget _workspace() {
    if (_preview case (:final pdf, :final taxPayable)) {
      return _buildPreview(pdf, taxPayable);
    }
    return _source == null ? _buildUpload() : _buildForm();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: StudioAmbientCanvas(
        accentColor: AppColors.skyPrimary,
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  if (_busy && _source != null) const LinearProgressIndicator(),
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  Expanded(child: _workspace()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
