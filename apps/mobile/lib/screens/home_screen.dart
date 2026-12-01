import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/studio_ui.dart';
import 'tax_document_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onOpenPdfEditor,
    required this.onOpenSalarySlip,
    required this.onOpenHistory,
  });

  final VoidCallback onOpenPdfEditor;
  final VoidCallback onOpenSalarySlip;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    _ToolIcon(
                      icon: Icons.layers_outlined,
                      color: AppColors.skyBright,
                      size: 37,
                    ),
                    SizedBox(width: 10),
                    Text('DigiTools', style: AppTextStyles.sectionTitle),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final showArtwork =
                        constraints.maxWidth >= 340 &&
                        MediaQuery.textScalerOf(context).scale(38) < 49;
                    return Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Ruang kerja dokumen',
                              style: AppTextStyles.screenTitle.copyWith(
                                fontSize: 38,
                                letterSpacing: -1.8,
                                height: 1.04,
                              ),
                            ),
                          ),
                        ),
                        if (showArtwork)
                          const SizedBox(
                            width: 146,
                            height: 128,
                            child: FittedBox(child: StudioDocumentArtwork()),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 22),
                _HomeTool(
                  title: 'Bank Statement',
                  description:
                      'Edit teks, transaksi, dan saldo di PDF rekening koran.',
                  icon: Icons.edit_document,
                  accent: AppColors.skyBright,
                  onTap: onOpenPdfEditor,
                ),
                const SizedBox(height: 10),
                _HomeTool(
                  title: 'Slip gaji',
                  description: 'Siapkan slip dengan PPh 21 dan BPJS.',
                  icon: Icons.receipt_long_outlined,
                  accent: AppColors.emeraldBright,
                  onTap: onOpenSalarySlip,
                ),
                const SizedBox(height: 10),
                _HomeTool(
                  title: 'Riwayat slip gaji',
                  description: 'Buka slip yang tersimpan di perangkat.',
                  icon: Icons.inventory_2_outlined,
                  accent: AppColors.textSecondary,
                  onTap: onOpenHistory,
                ),
                const SizedBox(height: 10),
                _HomeTool(
                  title: 'SPT Tahunan',
                  description:
                      'Perbarui penghasilan dan PPh pada PDF SPT Coretax.',
                  icon: Icons.description_outlined,
                  accent: AppColors.skyBright,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const TaxDocumentScreen(kind: TaxDocumentKind.spt),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _HomeTool(
                  title: 'Bukti Potong A1',
                  description:
                      'Perbarui penghasilan dan PPh 21 pada PDF bukti potong.',
                  icon: Icons.fact_check_outlined,
                  accent: AppColors.skyBright,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const TaxDocumentScreen(kind: TaxDocumentKind.a1),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 2),
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'File diproses di perangkat Anda.',
                        style: AppTextStyles.bodySecondary,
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
}

class _HomeTool extends StatelessWidget {
  const _HomeTool({
    required this.title,
    required this.description,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: StudioSurfaceCard(
        borderColor: accent.withValues(alpha: 0.25),
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Row(
          children: [
            _ToolIcon(icon: icon, color: accent, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.sectionTitle),
                  const SizedBox(height: 4),
                  Text(description, style: AppTextStyles.bodySecondary),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, color: accent, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ToolIcon extends StatelessWidget {
  const _ToolIcon({
    required this.icon,
    required this.color,
    required this.size,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.26)),
      ),
      child: SizedBox.square(
        dimension: size,
        child: Icon(icon, color: color, size: size * 0.49),
      ),
    );
  }
}
