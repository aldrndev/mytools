import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/pdf_models.dart';
import '../services/rust_core_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/document_upload_card.dart';
import '../widgets/studio_ui.dart';
import 'statement_bulk_edit_screen.dart';

class PdfEditorScreen extends StatefulWidget {
  const PdfEditorScreen({
    super.key,
    this.onDocumentActiveChanged,
    this.initialDocument,
  });

  final ValueChanged<bool>? onDocumentActiveChanged;
  final ({
    Uint8List bytes,
    String filename,
    ExtractedPdfDocumentModel document,
  })?
  initialDocument;

  @override
  State<PdfEditorScreen> createState() => _PdfEditorScreenState();
}

class _PdfEditorScreenState extends State<PdfEditorScreen> {
  final PdfViewerController _viewerController = PdfViewerController();
  final _exportButton = GlobalKey();

  Uint8List? _pdfBytes;
  String? _fileName;
  String? _password;
  ExtractedPdfDocumentModel? _extractedDoc;
  Uint8List? _statementPreview;
  StatementBulkEditSettings? _statementSettings;
  int _viewerDocumentVersion = 0;
  int _viewerStartPage = 1;
  bool _isBusy = false;
  bool _showTapBoxes = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialDocument case (
      :final bytes,
      :final filename,
      :final document,
    )) {
      _pdfBytes = bytes;
      _fileName = filename;
      _extractedDoc = document;
    }
  }

  void _notifyActiveDocument(bool active) {
    widget.onDocumentActiveChanged?.call(active);
  }

  void _closeDocument() {
    HapticFeedback.selectionClick();
    if (widget.initialDocument != null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _pdfBytes = null;
      _fileName = null;
      _password = null;
      _extractedDoc = null;
      _statementPreview = null;
      _statementSettings = null;
      _errorMessage = null;
    });
    _notifyActiveDocument(false);
  }

  Future<void> _pickPdfFile() async {
    setState(() => _errorMessage = null);

    final picked = await FilePicker.pickFile(
      dialogTitle: 'Pilih Dokumen PDF',
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      setState(() => _errorMessage = 'Gagal membaca file PDF yang dipilih.');
      return;
    }

    await _loadDocumentBytes(bytes, picked.name, password: null);
  }

  Future<void> _loadDocumentBytes(
    Uint8List bytes,
    String fileName, {
    required String? password,
  }) async {
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      final extracted = await RustCoreBridge.extractDocumentAsync(
        bytes,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _pdfBytes = bytes;
        _fileName = fileName;
        _password = password;
        _extractedDoc = extracted;
        _statementPreview = null;
        _statementSettings = null;
        _viewerDocumentVersion++;
        _viewerStartPage = 1;
        _isBusy = false;
      });
      _notifyActiveDocument(true);
    } on RustPdfCoreException catch (err) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      if (err.isPasswordError) {
        final entered = await _promptPassword(
          invalidAttempt: password != null && password.isNotEmpty,
        );
        if (entered != null && entered.isNotEmpty) {
          await _loadDocumentBytes(bytes, fileName, password: entered);
        }
      } else {
        setState(() => _errorMessage = err.message);
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = 'Gagal memproses dokumen PDF: $err';
      });
    }
  }

  Future<String?> _promptPassword({required bool invalidAttempt}) async {
    final controller = TextEditingController();
    var obscure = true;

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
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
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.amberWarning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: AppColors.amberWarning.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          color: AppColors.amberWarning,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dokumen Terenkripsi',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Dekripsi AES/RC4 diproses langsung di memori lokal',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    obscureText: obscure,
                    onSubmitted: (v) => Navigator.of(ctx).pop(v),
                    decoration: InputDecoration(
                      hintText: 'Masukkan password dokumen PDF...',
                      errorText: invalidAttempt
                          ? 'Password tidak sesuai, silakan periksa kembali'
                          : null,
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setSheetState(() => obscure = !obscure),
                        icon: Icon(
                          obscure
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StudioPrimaryButton(
                          label: 'Buka Dokumen',
                          icon: Icons.key_rounded,
                          onPressed: () =>
                              Navigator.of(ctx).pop(controller.text),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openEditItemSheet(EditablePdfTextItem item) async {
    HapticFeedback.selectionClick();
    final controller = TextEditingController(text: item.text);
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );

    final updated = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final alignColor = item.isNumeric
            ? AppColors.emeraldBright
            : AppColors.skyBright;
        return StudioSheetBody(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Edit Operator Teks',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: alignColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: alignColor.withValues(alpha: 0.36),
                      ),
                    ),
                    child: Text(
                      item.isNumeric
                          ? 'RATA-KANAN • ANGKA'
                          : 'RATA-KIRI • TEKS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: alignColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bgPrimary,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'HALAMAN ${item.pageIndex + 1} • ${item.fontName.toUpperCase()}',
                          style: AppTextStyles.eyebrow.copyWith(fontSize: 10),
                        ),
                        Text(
                          '${item.fontSize.toStringAsFixed(1)} pt',
                          style: AppTextStyles.monoLabel.copyWith(
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.originalText,
                      style: AppTextStyles.monoLabel.copyWith(
                        fontSize: 12.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Nilai Baru',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: controller,
                autofocus: true,
                textAlign: item.isNumeric ? TextAlign.right : TextAlign.left,
                keyboardType: TextInputType.text,
                onSubmitted: (v) => Navigator.of(ctx).pop(v),
                style: TextStyle(
                  fontFamily: item.isNumeric ? 'Menlo' : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: InputDecoration(
                  hintText: 'Masukkan teks pengganti...',
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: alignColor, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  if (item.isModified) ...[
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(item.originalText),
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('Reset'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StudioPrimaryButton(
                      label: 'Terapkan',
                      icon: Icons.check_rounded,
                      color: item.isNumeric
                          ? AppColors.emeraldPrimary
                          : AppColors.skyPrimary,
                      deepColor: item.isNumeric
                          ? AppColors.emeraldDeep
                          : AppColors.skyDeep,
                      onPressed: () => Navigator.of(ctx).pop(controller.text),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (updated != null && mounted) {
      setState(() {
        item.text = updated;
      });
    }
  }

  void _openModifiedItemsSheet() {
    final doc = _extractedDoc;
    if (doc == null) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final modified = doc.modifiedItems;
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
              ),
              child: StudioSheetBody(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'INSPEKTOR STREAM DIFF',
                              style: AppTextStyles.eyebrow.copyWith(
                                color: AppColors.emeraldBright,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${modified.length} Perubahan Aktif',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),
                        if (modified.isNotEmpty)
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                for (final m in modified) {
                                  m.text = m.originalText;
                                }
                              });
                              Navigator.of(ctx).pop();
                            },
                            icon: const Icon(
                              Icons.restart_alt_rounded,
                              size: 17,
                              color: AppColors.dangerRed,
                            ),
                            label: const Text(
                              'Reset Semua',
                              style: TextStyle(color: AppColors.dangerRed),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (modified.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 28,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.bgPrimary,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.touch_app_outlined,
                              size: 30,
                              color: AppColors.textMuted,
                            ),
                            SizedBox(height: 10),
                            Text(
                              'Belum ada token teks yang dimodifikasi.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Ketuk teks pada PDF untuk mengedit.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: modified.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final item = modified[idx];
                            return Material(
                              color: AppColors.bgElevated,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  _viewerController.goToPage(
                                    pageNumber: item.pageIndex + 1,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    11,
                                    8,
                                    11,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.borderSubtle,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.bgPrimary,
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                          border: Border.all(
                                            color: AppColors.borderSubtle,
                                          ),
                                        ),
                                        child: Text(
                                          'P.${item.pageIndex + 1}',
                                          style: AppTextStyles.monoLabel
                                              .copyWith(fontSize: 11),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.originalText,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTextStyles.monoLabel
                                                  .copyWith(
                                                    fontSize: 11.5,
                                                    color: AppColors.textMuted,
                                                    decoration: TextDecoration
                                                        .lineThrough,
                                                  ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              item.text,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTextStyles.monoLabel
                                                  .copyWith(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        AppColors.emeraldBright,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Kembalikan ke teks asli',
                                        onPressed: () {
                                          setState(
                                            () => item.text = item.originalText,
                                          );
                                          setSheetState(() {});
                                        },
                                        icon: const Icon(
                                          Icons.undo_rounded,
                                          size: 19,
                                          color: AppColors.textSecondary,
                                        ),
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
      },
    );
  }

  Future<void> _openStatementBulkEdit() async {
    final source = _pdfBytes;
    if (source == null || _isBusy) return;
    final result = await Navigator.of(context).push<StatementBulkEditResult>(
      MaterialPageRoute(
        builder: (context) => StatementBulkEditScreen(
          bytes: source,
          password: _password,
          settings: _statementSettings,
        ),
      ),
    );
    if (!mounted || result == null || !identical(source, _pdfBytes)) return;
    _showStatementPreview(
      result.bytes,
      settings: result.settings,
      firstPage:
          _statementPreview == null ||
              _statementSettings?.groupId != result.settings.groupId
          ? result.firstPage
          : null,
    );
  }

  void _showStatementPreview(
    Uint8List? bytes, {
    StatementBulkEditSettings? settings,
    int? firstPage,
  }) {
    final page = _viewerController.isReady
        ? _viewerController.pageNumber
        : null;
    setState(() {
      _statementPreview = bytes;
      _statementSettings = settings ?? _statementSettings;
      _viewerDocumentVersion++;
      _viewerStartPage = firstPage ?? page ?? 1;
      _errorMessage = null;
    });
  }

  Future<void> _exportEditedPdf({
    required bool printDirectly,
    bool saveToDevice = false,
  }) async {
    final sourceBytes = _pdfBytes;
    final doc = _extractedDoc;
    if (sourceBytes == null || doc == null || _isBusy) return;

    final preview = _statementPreview;
    final modified = doc.modifiedItems;
    if (preview == null && modified.isEmpty) return;

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      final editedBytes =
          preview ??
          await RustCoreBridge.editPdfBytesAsync(
            sourceBytes,
            modifiedItems: modified,
            password: _password,
          );
      if (!mounted) return;

      final name = _fileName ?? 'dokumen.pdf';
      final outName = name.startsWith('edited-') ? name : 'edited-$name';
      if (saveToDevice) {
        final saved = await FilePicker.saveFile(
          fileName: outName,
          bytes: editedBytes,
          mimeType: 'application/pdf',
          dialogTitle: 'Simpan PDF',
        );
        if (mounted && saved != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('PDF disimpan.')));
        }
        return;
      }
      if (printDirectly) {
        await Printing.layoutPdf(
          name: outName,
          onLayout: (_) async => editedBytes,
        );
        return;
      }

      final box = _exportButton.currentContext?.findRenderObject();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(editedBytes, mimeType: 'application/pdf')],
          fileNameOverrides: [outName],
          subject: outName,
          sharePositionOrigin: box is RenderBox && box.hasSize
              ? box.localToGlobal(Offset.zero) & box.size
              : null,
        ),
      );
    } catch (err) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal menyimpan perubahan PDF: $err');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _saveStatementPreview() async {
    final bytes = _statementPreview;
    if (bytes == null || _isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final saved = await FilePicker.saveFile(
        fileName: 'edited-${_fileName ?? 'dokumen.pdf'}',
        bytes: bytes,
        mimeType: 'application/pdf',
        dialogTitle: 'Simpan PDF',
      );
      if (!mounted || saved == null) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PDF disimpan.')));
    } catch (err) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal menyimpan PDF: $err');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  List<Widget> _buildPageOverlays(
    BuildContext context,
    Rect pageRectInViewer,
    PdfPage page,
  ) {
    final doc = _extractedDoc;
    if (doc == null) return const [];
    final pageIdx = page.pageNumber - 1;
    if (pageIdx < 0 || pageIdx >= doc.pages.length) return const [];

    final pageModel = doc.pages[pageIdx];
    if (pageModel.width <= 0) return const [];

    final scale = pageRectInViewer.width / pageModel.width;

    return pageModel.textItems.map((item) {
      final scaledX = item.x * scale;
      final scaledY = item.y * scale;
      final scaledFontSize = (item.fontSize * scale).clamp(4.0, 200.0);
      final originalScaledWidth = item.width * scale;
      final scaledHeight =
          (item.height * scale) + (4.0 * scale).clamp(2.0, 8.0);
      final topPos = (scaledY - scaledFontSize).clamp(
        0.0,
        pageRectInViewer.height,
      );

      final dynamicWidth = item.isModified
          ? (originalScaledWidth > scaledFontSize * item.text.length * 0.6
                ? originalScaledWidth
                : scaledFontSize * item.text.length * 0.6)
          : originalScaledWidth;

      final rightAnchor =
          pageRectInViewer.width - (scaledX + originalScaledWidth);

      final showBorder = item.isModified || _showTapBoxes;
      final borderColor = item.isModified
          ? AppColors.emeraldPrimary.withValues(alpha: 0.9)
          : AppColors.skyPrimary.withValues(alpha: 0.28);

      final visualChild = Container(
        constraints: BoxConstraints(
          minWidth: originalScaledWidth.clamp(12.0, pageRectInViewer.width),
          minHeight: scaledHeight.clamp(10.0, pageRectInViewer.height),
        ),
        padding: EdgeInsets.only(
          left:
              item.isNumeric &&
                  item.isModified &&
                  item.text.length > item.originalText.length
              ? (item.text.length - item.originalText.length) *
                    scaledFontSize *
                    0.55
              : 1.0,
          right: 1.0,
        ),
        alignment: item.isNumeric
            ? Alignment.centerRight
            : Alignment.centerLeft,
        decoration: BoxDecoration(
          color: item.isModified ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(2),
          border: showBorder ? Border.all(color: borderColor, width: 1) : null,
        ),
        child: item.isModified
            ? Text(
                item.text,
                maxLines: 1,
                softWrap: false,
                textAlign: item.isNumeric ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  color: const Color(0xFF111111),
                  fontSize: scaledFontSize,
                  height: 1.0,
                  fontWeight: item.fontName.toLowerCase().contains('bold')
                      ? FontWeight.w700
                      : FontWeight.w400,
                ),
              )
            : const SizedBox.shrink(),
      );

      final region = PdfOverlayInteractionRegion(
        onTap: (_) {
          _openEditItemSheet(item);
          return true;
        },
        child: visualChild,
      );

      if (item.isNumeric) {
        return Positioned(
          top: topPos,
          right: rightAnchor,
          height: scaledHeight,
          child: region,
        );
      }

      return Positioned(
        top: topPos,
        left: scaledX,
        width: dynamicWidth,
        height: scaledHeight,
        child: region,
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final hasDoc = _pdfBytes != null && _extractedDoc != null;
    final modifiedCount = _extractedDoc?.modifiedItems.length ?? 0;
    final preview = _statementPreview;

    return Stack(
      children: [
        if (!hasDoc)
          _buildEmptyStudioWorkspace()
        else
          Column(
            children: [
              _buildActiveWorkbenchTopBar(),
              if (_errorMessage != null) _buildErrorBanner(_errorMessage!),
              Expanded(
                child: PdfViewer.data(
                  preview ?? _pdfBytes!,
                  sourceName:
                      '${_fileName ?? 'document.pdf'}#$_viewerDocumentVersion',
                  controller: _viewerController,
                  initialPageNumber: _viewerStartPage,
                  passwordProvider: () async => _password,
                  params: PdfViewerParams(
                    backgroundColor: AppColors.bgPrimary,
                    pageOverlaysBuilder: preview == null
                        ? _buildPageOverlays
                        : null,
                  ),
                ),
              ),
              _buildBottomWorkbenchDock(modifiedCount),
            ],
          ),
        if (_isBusy)
          Container(
            color: Colors.black.withValues(alpha: 0.72),
            alignment: Alignment.center,
            child: StudioSurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              borderColor: AppColors.skyPrimary.withValues(alpha: 0.4),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: AppColors.skyBright,
                    ),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Memproses PDF…',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveWorkbenchTopBar() {
    final totalPages = _extractedDoc?.totalPages ?? 0;
    final isPreview = _statementPreview != null;
    final returnsToTaxForm = widget.initialDocument != null;
    final isUnlocked = _password != null && _password!.isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: StudioGlass(
          padding: const EdgeInsets.all(6),
          child: Row(
            children: [
              StudioActionPill(
                icon: isPreview || returnsToTaxForm
                    ? Icons.arrow_back_rounded
                    : Icons.close_rounded,
                label: isPreview || returnsToTaxForm ? 'Kembali' : 'Tutup',
                tooltip: returnsToTaxForm
                    ? 'Kembali ke formulir pajak'
                    : isPreview
                    ? 'Kembali ke editor'
                    : 'Tutup dokumen',
                onTap: _isBusy
                    ? null
                    : isPreview
                    ? () => _showStatementPreview(null)
                    : _closeDocument,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fileName ?? 'Dokumen PDF',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (isUnlocked) ...[
                          const Icon(
                            Icons.lock_open_rounded,
                            size: 12,
                            color: AppColors.amberWarning,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            isPreview
                                ? 'Pratinjau · $totalPages halaman'
                                : returnsToTaxForm
                                ? 'Edit manual · $totalPages halaman'
                                : '$totalPages halaman',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.eyebrow.copyWith(
                              fontSize: 9.8,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MenuAnchor(
                menuChildren: [
                  if (isPreview) ...[
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.print_outlined),
                      onPressed: () => _exportEditedPdf(printDirectly: true),
                      child: const Text('Cetak'),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.ios_share_rounded),
                      onPressed: () => _exportEditedPdf(printDirectly: false),
                      child: const Text('Bagikan PDF'),
                    ),
                  ] else ...[
                    if (!returnsToTaxForm)
                      MenuItemButton(
                        leadingIcon: const Icon(Icons.calculate_outlined),
                        onPressed: _openStatementBulkEdit,
                        child: const Text('Edit transaksi otomatis'),
                      ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.crop_free_rounded),
                      onPressed: () =>
                          setState(() => _showTapBoxes = !_showTapBoxes),
                      child: Text(
                        _showTapBoxes
                            ? 'Sembunyikan batas teks'
                            : 'Tampilkan batas teks',
                      ),
                    ),
                  ],
                  if (!returnsToTaxForm)
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.folder_open_rounded),
                      onPressed: _pickPdfFile,
                      child: const Text('Buka PDF lain'),
                    ),
                ],
                builder: (context, controller, child) => StudioActionPill(
                  icon: Icons.more_horiz_rounded,
                  label: 'Opsi',
                  onTap: _isBusy
                      ? null
                      : controller.isOpen
                      ? controller.close
                      : controller.open,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyStudioWorkspace() {
    return Column(
      children: [
        const StudioScreenHeader(title: 'Bank Statement'),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMessage != null) ...[
                      _buildErrorBanner(
                        _errorMessage!,
                        margin: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 12),
                    ],
                    DocumentUploadCard(
                      title: 'Buka rekening koran',
                      description: 'Pilih PDF rekening koran untuk mengedit teks, transaksi, atau saldo.',
                      isBusy: _isBusy,
                      onPick: _pickPdfFile,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomWorkbenchDock(int modifiedCount) {
    final isPreview = _statementPreview != null;
    final canExport = modifiedCount > 0 && !_isBusy;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: StudioGlass(
            padding: const EdgeInsets.all(6),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                if (isPreview) ...[
                  StudioActionPill(
                    icon: Icons.calculate_outlined,
                    label: 'Ubah pengaturan',
                    onTap: _isBusy ? null : _openStatementBulkEdit,
                  ),
                  StudioPrimaryButton(
                    key: _exportButton,
                    compact: true,
                    label: 'Simpan PDF',
                    icon: Icons.save_alt_rounded,
                    color: AppColors.emeraldPrimary,
                    deepColor: AppColors.emeraldDeep,
                    onPressed: _isBusy ? null : _saveStatementPreview,
                  ),
                ] else ...[
                  StudioActionPill(
                    icon: Icons.difference_outlined,
                    label: modifiedCount > 0
                        ? 'Perubahan ($modifiedCount)'
                        : 'Perubahan',
                    tooltip: 'Lihat perubahan',
                    active: modifiedCount > 0,
                    accentColor: AppColors.emeraldBright,
                    onTap: _openModifiedItemsSheet,
                  ),
                  StudioActionPill(
                    icon: Icons.print_outlined,
                    label: 'Cetak',
                    tooltip: 'Cetak PDF hasil edit',
                    onTap: canExport
                        ? () => _exportEditedPdf(printDirectly: true)
                        : null,
                  ),
                  StudioPrimaryButton(
                    key: _exportButton,
                    compact: true,
                    label: widget.initialDocument == null
                        ? 'Bagikan PDF'
                        : 'Simpan PDF',
                    icon: widget.initialDocument == null
                        ? Icons.ios_share_rounded
                        : Icons.save_alt_rounded,
                    color: AppColors.emeraldPrimary,
                    deepColor: AppColors.emeraldDeep,
                    onPressed: canExport
                        ? () => _exportEditedPdf(
                            printDirectly: false,
                            saveToDevice: widget.initialDocument != null,
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(
    String message, {
    EdgeInsetsGeometry margin = const EdgeInsets.fromLTRB(16, 10, 16, 0),
  }) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.dangerRed.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.dangerRed.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.dangerRed,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFFFECDD3)),
            ),
          ),
        ],
      ),
    );
  }
}
