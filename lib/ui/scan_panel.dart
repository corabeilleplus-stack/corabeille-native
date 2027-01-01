// Zone de scan d'un appareil sans caméra de scan (ordinateur) : la douchette tape le code dans
// le champ de saisie (qui garde la main), une caméra branchée peut être allumée là où le système
// la gère, et le téléphone jumelé reste un autre moyen. Voir lib/core/capabilities.dart.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/capabilities.dart';
import '../core/scan_pair.dart';
import 'common.dart';
import 'qr_view.dart';
import '../strings.dart';
import '../theme.dart';

class DeskScanPanel extends StatelessWidget {
  const DeskScanPanel({super.key, required this.caps, this.onExternalCamera, this.onCode, this.compact = false});

  final DeviceCaps caps;

  /// Allume une caméra branchée (proposé seulement si l'appareil la gère).
  final VoidCallback? onExternalCamera;

  /// Version courte (bandeau au-dessus d'une liste).
  final bool compact;

  /// Code reçu du téléphone jumelé (traité comme un code tapé).
  final void Function(String code)? onCode;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final lines = <Widget>[
      if (caps.keyboardScanner)
        _Line(Icons.barcode_reader, s.t('scanDeskScanner'), key: const Key('scan-desk-scanner')),
      if (caps.pairedPhoneScan && onCode != null)
        PhonePairTile(onCode: onCode!)
      else if (caps.pairedPhoneScan)
        _Line(Icons.smartphone, s.t('scanDeskPhone')),
      _Line(Icons.keyboard, s.t('scanDeskManual')),
    ];
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 20),
        // Défilement si la place manque (petit écran en gros caractères : débordement de 99 px relevé par l'audit
        // des écrans du 31/12/2026).
        child: Center(
          child: SingleChildScrollView(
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

/// Jumeler le téléphone de la même personne : QR à viser avec le scanner de l'application ;
/// chaque code scanné ensuite arrive ici (lib/core/scan_pair.dart).
class PhonePairTile extends StatefulWidget {
  const PhonePairTile({super.key, required this.onCode});
  final void Function(String code) onCode;
  @override
  State<PhonePairTile> createState() => _PhonePairTileState();
}

class _PhonePairTileState extends State<PhonePairTile> {
  PairedReceiver? _rx;
  StreamSubscription<String>? _sub;
  String? _qr;
  int _count = 0;
  bool _busy = false;

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    final rx = PairedReceiver(AppScope.of(context).api);
    try {
      final qr = await rx.start();
      _sub = rx.codes.listen((c) {
        if (mounted) setState(() => _count++);
        widget.onCode(c);
      });
      if (!mounted) {
        await rx.dispose();
        return;
      }
      setState(() {
        _rx = rx;
        _qr = qr;
      });
      await _show();
    } catch (e) {
      await rx.dispose();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _show() async {
    final qr = _qr;
    if (qr == null) return;
    final s = S.of(context);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        key: const Key('pair-dialog'),
        title: Text(s.t('pairTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrView(qr, size: 240),
            const SizedBox(height: 12),
            Text(s.t('pairHelp'), textAlign: TextAlign.center),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(s.t('close')))],
      ),
    );
  }

  Future<void> _stop() async {
    final sub = _sub, rx = _rx;
    setState(() {
      _sub = null;
      _rx = null;
      _qr = null;
      _count = 0;
    });
    unawaited(sub?.cancel());
    await rx?.dispose();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_rx?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_rx == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: OutlinedButton.icon(
          key: const Key('pair-start'),
          onPressed: _busy ? null : _start,
          icon: const Icon(Icons.smartphone),
          label: Text(s.t('pairStart')),
        ),
      );
    }
    return Card(
      child: ListTile(
        key: const Key('pair-active'),
        leading: const Icon(Icons.phonelink_ring, color: Brand.gold),
        title: Text(s.t('pairActive')),
        subtitle: Text(s.t('pairCount', {'n': '$_count'})),
        onTap: _show,
        trailing: IconButton(
          key: const Key('pair-stop'),
          tooltip: s.t('pairStop'),
          onPressed: _stop,
          icon: const Icon(Icons.link_off),
        ),
      ),
    );
  }
}
