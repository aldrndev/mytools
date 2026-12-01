import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../models/payroll_models.dart';
import '../services/salary_slip_pdf_builder.dart';
import '../theme/app_theme.dart';
import 'studio_ui.dart';

class SalarySlipPreview extends StatefulWidget {
  const SalarySlipPreview({
    super.key,
    required this.data,
    required this.templateId,
    this.primaryAction,
  });

  final SalarySlipData data;
  final SlipTemplateId templateId;
  final Widget? primaryAction;

  @override
  State<SalarySlipPreview> createState() => _SalarySlipPreviewState();
}

class _SalarySlipPreviewState extends State<SalarySlipPreview> {
  late final Future<PrintingInfo> _capabilities = Printing.info();
  bool _exporting = false;

  PdfPageFormat get _pageFormat =>
      widget.data.orientation == SlipOrientation.landscape
      ? PdfPageFormat.a4.landscape
      : PdfPageFormat.a4;

  String get _filename {
    final id = widget.data.employee.employeeId.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '-',
    );
    final period = widget.data.period;
    return 'slip-gaji-$id-${period.year}-${period.month.toString().padLeft(2, '0')}.pdf';
  }

  Future<Uint8List> _buildDocument(PdfPageFormat _) =>
      SalarySlipPdfBuilder.buildPdf(
        data: widget.data,
        templateId: widget.templateId,
      );

  Future<void> _exportPdf({required bool print, Rect? shareBounds}) async {
    if (_exporting) return;
    setState(() => _exporting = true);

    final format = _pageFormat;
    final filename = _filename;
    try {
      final bytes = await _buildDocument(format);
      if (!mounted) return;
      if (print) {
        await Printing.layoutPdf(
          onLayout: (_) => bytes,
          name: filename,
          format: format,
        );
      } else {
        await Printing.sharePdf(
          bytes: bytes,
          filename: filename,
          bounds: shareBounds,
        );
      }
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            print ? 'Gagal membuka menu cetak.' : 'Gagal membagikan PDF.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _buildDocumentViewport() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const inset = 16.0;
        final format = _pageFormat;
        final ratio = format.width / format.height;
        final pageWidth = math.min(
          680.0,
          math.min(
            math.max(1.0, constraints.maxWidth - 2 * inset),
            math.max(140.0, (constraints.maxHeight - 2 * inset) * ratio),
          ),
        );
        final topInset = math.max(
          inset,
          (constraints.maxHeight - pageWidth / ratio) / 2,
        );

        return ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: PdfPreview(
            key: ValueKey((widget.templateId, widget.data.orientation)),
            build: _buildDocument,
            initialPageFormat: format,
            useActions: false,
            canDebug: false,
            maxPageWidth: pageWidth + 2 * inset,
            padding: EdgeInsets.fromLTRB(inset, topInset, inset, inset),
            previewPageMargin: EdgeInsets.zero,
            scrollViewDecoration: const BoxDecoration(
              color: AppColors.bgSurface,
            ),
            onError: (_, _) => const Center(
              child: Text('Pratinjau PDF tidak dapat ditampilkan.'),
            ),
          ),
        );
      },
    );
  }

  Rect? _shareAnchor(BuildContext context) {
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return null;
    return render.localToGlobal(Offset.zero) & render.size;
  }

  Widget _buildExportActions() {
    return FutureBuilder<PrintingInfo>(
      future: _capabilities,
      builder: (context, snapshot) {
        final info = snapshot.data;
        final style = TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: AppColors.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        );
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              style: style,
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('Cetak PDF'),
              onPressed: !_exporting && info?.canPrint == true
                  ? () => _exportPdf(print: true)
                  : null,
            ),
            Builder(
              builder: (context) => TextButton.icon(
                style: style,
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text('Bagikan PDF'),
                onPressed: !_exporting && info?.canShare == true
                    ? () => _exportPdf(
                        print: false,
                        shareBounds: _shareAnchor(context),
                      )
                    : null,
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryAction = widget.primaryAction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _buildDocumentViewport()),
        const SizedBox(height: 12),
        StudioGlass(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildExportActions(),
              if (primaryAction != null) ...[
                const SizedBox(height: 2),
                primaryAction,
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
