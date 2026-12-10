// Zone de scan d'un appareil sans caméra de scan (ordinateur) : la douchette tape le code dans
// le champ de saisie (qui garde la main), une caméra branchée peut être allumée là où le système
// la gère, et le téléphone jumelé reste un autre moyen. Voir lib/core/capabilities.dart.
import 'package:material_ui/material_ui.dart';

import '../core/capabilities.dart';
import '../strings.dart';
import '../theme.dart';

class DeskScanPanel extends StatelessWidget {
  const DeskScanPanel({super.key, required this.caps, this.onExternalCamera, this.compact = false});

  final DeviceCaps caps;

  /// Allume une caméra branchée (proposé seulement si l'appareil la gère).
  final VoidCallback? onExternalCamera;

  /// Version courte (bandeau au-dessus d'une liste).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final lines = <Widget>[
      if (caps.keyboardScanner)
        _Line(Icons.barcode_reader, s.t('scanDeskScanner'), key: const Key('scan-desk-scanner')),
      if (caps.pairedPhoneScan) _Line(Icons.phone_android, s.t('scanDeskPhone')),
      _Line(Icons.keyboard, s.t('scanDeskManual')),
    ];
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!compact) ...[
                  const Icon(Icons.qr_code_scanner, size: 48, color: Brand.gold),
                  const SizedBox(height: 8),
                  Text(s.t('scanDeskTitle'), style: t.titleMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                ],
                ...lines,
                if (caps.externalCameraScan && onExternalCamera != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(
                      key: const Key('scan-external-camera'),
                      onPressed: onExternalCamera,
                      icon: const Icon(Icons.videocam_outlined),
                      label: Text(s.t('scanDeskCamera')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: Brand.gold),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
          ],
        ),
      );
}
