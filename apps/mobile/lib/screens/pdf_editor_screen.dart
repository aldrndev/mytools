import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/pdf_models.dart';
import '../services/rust_core_bridge.dart';
import '../theme/app_theme.dart';

class PdfEditorScreen extends StatefulWidget {
  const PdfEditorScreen({super.key});

  @override
  State<PdfEditorScreen> createState() => _PdfEditorScreenState();
}

class _PdfEditorScreenState extends State<PdfEditorScreen> {
  final PdfViewerController _viewerController = PdfViewerController();

  Uint8List? _pdfBytes;
  String? _fileName;
  String? _password;
  ExtractedPdfDocumentModel? _extractedDoc;
  bool _isBusy = false;
  bool _showTapBoxes = true;
  String? _errorMessage;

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
        _isBusy = false;
      });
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
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.amberWarning.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.lock_outline,
                          color: AppColors.amberWarning,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PDF Terkunci Password',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Dekripsi dilakukan lokal di memori perangkat',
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
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    obscureText: obscure,
                    onSubmitted: (v) => Navigator.of(ctx).pop(v),
                    decoration: InputDecoration(
                      labelText: 'Password PDF',
                      errorText: invalidAttempt
                          ? 'Password salah, silakan coba lagi'
                          : null,
                      suffixIcon: IconButton(
                        onPressed: () => setSheetState(() => obscure = !obscure),
                        icon: Icon(
                          obscure ? Icons.visibility_off : Icons.visibility,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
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
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.of(ctx).pop(controller.text),
                          child: const Text('Buka PDF'),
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
    final controller = TextEditingController(text: item.text);
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );

    final updated = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Edit Teks Dokumen',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (item.isNumeric
                              ? AppColors.emeraldPrimary
                              : AppColors.indigoPrimary)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      item.isNumeric ? 'Nominal Rata-Kanan' : 'Teks Rata-Kiri',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: item.isNumeric
                            ? AppColors.emeraldPrimary
                            : AppColors.indigoPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.bgPrimary,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Text(
                  'Teks asli: ${item.originalText}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                textAlign: item.isNumeric ? TextAlign.right : TextAlign.left,
                keyboardType: TextInputType.text,
                onSubmitted: (v) => Navigator.of(ctx).pop(v),
                decoration: const InputDecoration(
                  labelText: 'Teks Baru',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (item.isModified) ...[
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(item.originalText),
                      icon: const Icon(Icons.restore, size: 18),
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
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(controller.text),
                      child: const Text('Terapkan'),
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
      backgroundColor: AppColors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final modified = doc.modifiedItems;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Daftar Perubahan (${modified.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (modified.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                for (final m in modified) {
                                  m.text = m.originalText;
                                }
                              });
                              Navigator.of(ctx).pop();
                            },
                            child: const Text('Reset Semua'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (modified.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Belum ada perubahan. Ketuk teks pada dokumen untuk mengedit.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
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
                            return ListTile(
                              tileColor: AppColors.bgElevated,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              title: Text(
                                item.text,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.emeraldPrimary,
                                ),
                              ),
                              subtitle: Text(
                                'Hal. ${item.pageIndex + 1} • Asli: ${item.originalText}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _viewerController.goToPage(
                                  pageNumber: item.pageIndex + 1,
                                );
                              },
                              trailing: IconButton(
                                tooltip: 'Batalkan perubahan ini',
                                onPressed: () {
                                  setState(() => item.text = item.originalText);
                                  setSheetState(() {});
                                },
                                icon: const Icon(Icons.undo, size: 20),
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

  Future<void> _exportEditedPdf({required bool printDirectly}) async {
    final sourceBytes = _pdfBytes;
    final doc = _extractedDoc;
    if (sourceBytes == null || doc == null) return;

    final modified = doc.modifiedItems;
    if (modified.isEmpty) return;

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      final editedBytes = await RustCoreBridge.editPdfBytesAsync(
        sourceBytes,
        modifiedItems: modified,
        password: _password,
      );

      final outName = 'edited-${_fileName ?? 'statement.pdf'}';
      if (printDirectly) {
        if (mounted) setState(() => _isBusy = false);
        await Printing.layoutPdf(
          name: outName,
          onLayout: (_) async => editedBytes,
        );
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final outPath = p.join(tempDir.path, outName);
      await File(outPath).writeAsBytes(editedBytes, flush: true);

      if (mounted) setState(() => _isBusy = false);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(outPath, mimeType: 'application/pdf')],
          subject: outName,
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _errorMessage = 'Gagal menyimpan perubahan PDF: $err';
      });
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
      final scaledHeight = (item.height * scale) + (4.0 * scale).clamp(2.0, 8.0);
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
          ? AppColors.emeraldPrimary.withValues(alpha: 0.85)
          : AppColors.indigoPrimary.withValues(alpha: 0.28);

      final visualChild = Container(
        constraints: BoxConstraints(
          minWidth: originalScaledWidth.clamp(12.0, pageRectInViewer.width),
          minHeight: scaledHeight.clamp(10.0, pageRectInViewer.height),
        ),
        padding: EdgeInsets.only(
          left: item.isNumeric &&
                  item.isModified &&
                  item.text.length > item.originalText.length
              ? (item.text.length - item.originalText.length) *
                  scaledFontSize *
                  0.55
              : 1.0,
          right: 1.0,
        ),
        alignment:
            item.isNumeric ? Alignment.centerRight : Alignment.centerLeft,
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

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasDoc ? (_fileName ?? 'Dokumen PDF') : 'Bank Statement Editor',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              hasDoc
                  ? '${_extractedDoc!.totalPages} halaman • Ketuk teks untuk mengedit'
                  : 'Edit PDF presisi tinggi 100% offline',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          if (hasDoc) ...[
            IconButton(
              tooltip: _showTapBoxes
                  ? 'Sembunyikan garis bantu teks'
                  : 'Tampilkan garis bantu teks',
              onPressed: () => setState(() => _showTapBoxes = !_showTapBoxes),
              icon: Icon(
                _showTapBoxes ? Icons.grid_on_rounded : Icons.grid_off_rounded,
                color: _showTapBoxes
                    ? AppColors.indigoPrimary
                    : AppColors.textSecondary,
              ),
            ),
            IconButton(
              tooltip: 'Ganti file PDF',
              onPressed: _isBusy ? null : _pickPdfFile,
              icon: const Icon(Icons.folder_open_outlined),
            ),
            IconButton(
              tooltip: 'Tutup dokumen',
              onPressed: _isBusy
                  ? null
                  : () {
                      setState(() {
                        _pdfBytes = null;
                        _fileName = null;
                        _password = null;
                        _extractedDoc = null;
                        _errorMessage = null;
                      });
                    },
              icon: const Icon(Icons.close),
            ),
          ],
        ],
      ),
      body: Stack(
        children: [
          if (!hasDoc)
            _buildEmptyLanding()
          else
            Column(
              children: [
                if (_errorMessage != null) _buildErrorBanner(_errorMessage!),
                Expanded(
                  child: PdfViewer.data(
                    _pdfBytes!,
                    sourceName: _fileName ?? 'document.pdf',
                    controller: _viewerController,
                    passwordProvider: () async => _password,
                    params: PdfViewerParams(
                      backgroundColor: AppColors.bgPrimary,
                      pageOverlaysBuilder: _buildPageOverlays,
                    ),
                  ),
                ),
                _buildBottomActionBar(modifiedCount),
              ],
            ),
          if (_isBusy)
            Container(
              color: Colors.black.withValues(alpha: 0.65),
              alignment: Alignment.center,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 22,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      CircularProgressIndicator(),
                      SizedBox(height: 14),
                      Text(
                        'Memproses PDF via Rust Engine...',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyLanding() {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_errorMessage != null) ...[
                  _buildErrorBanner(_errorMessage!),
                  const SizedBox(height: 16),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color:
                                AppColors.indigoPrimary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.edit_document,
                            size: 34,
                            color: AppColors.indigoPrimary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Buka & Edit PDF Mutasi / Dokumen',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Mengedit operator content stream PDF secara langsung agar font asli, garis tabel, dan perataan angka nominal tetap presisi.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _isBusy ? null : _pickPdfFile,
                            icon: const Icon(Icons.upload_file_rounded),
                            label: const Text('Pilih File PDF'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Expanded(
                      child: _FeatureTile(
                        icon: Icons.bolt,
                        title: 'Format Utuh',
                        subtitle: 'Font & tabel asli terjaga',
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: _FeatureTile(
                        icon: Icons.shield_outlined,
                        title: '100% Offline',
                        subtitle: 'Tanpa server / internet',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActionBar(int modifiedCount) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: const BoxDecoration(
          color: AppColors.bgSurface,
          border: Border(top: BorderSide(color: AppColors.borderSubtle)),
        ),
        child: Row(
          children: [
            OutlinedButton.icon(
              onPressed: _openModifiedItemsSheet,
              icon: Badge(
                isLabelVisible: modifiedCount > 0,
                label: Text('$modifiedCount'),
                backgroundColor: AppColors.emeraldPrimary,
                child: const Icon(Icons.checklist_rounded, size: 20),
              ),
              label: const Text('Perubahan'),
            ),
            const SizedBox(width: 10),
            IconButton.outlined(
              tooltip: 'Cetak PDF hasil edit',
              onPressed: modifiedCount == 0 || _isBusy
                  ? null
                  : () => _exportEditedPdf(printDirectly: true),
              icon: const Icon(Icons.print_outlined),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.emeraldPrimary,
                ),
                onPressed: modifiedCount == 0 || _isBusy
                    ? null
                    : () => _exportEditedPdf(printDirectly: false),
                icon: const Icon(Icons.ios_share_rounded, size: 19),
                label: const Text('Simpan & Bagikan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.dangerRed.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.dangerRed.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.dangerRed, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFFFCA5A5)),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.emeraldPrimary, size: 22),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
