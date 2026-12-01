import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'studio_ui.dart';

class DocumentUploadCard extends StatelessWidget {
  const DocumentUploadCard({
    super.key,
    required this.title,
    required this.description,
    required this.isBusy,
    required this.onPick,
  });

  final String title;
  final String description;
  final bool isBusy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioSurfaceCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: StudioDocumentArtwork()),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyles.screenTitle.copyWith(fontSize: 25),
              ),
              const SizedBox(height: 9),
              Text(
                description,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySecondary,
              ),
              const SizedBox(height: 20),
              StudioPrimaryButton(
                label: 'Pilih file PDF',
                icon: Icons.folder_open_rounded,
                onPressed: isBusy ? null : onPick,
              ),
              if (isBusy) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: const Text(
                    'Memproses PDF…',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodySecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'File diproses di perangkat Anda.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySecondary,
        ),
      ],
    );
  }
}
