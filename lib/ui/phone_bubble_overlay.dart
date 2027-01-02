// Contenu de la bulle abeille affichée par-dessus les autres applications (moteur séparé,
// point d'entrée overlayMain dans main.dart). Ouvre CORABEILLE par le canal « corabeille/bulle »
// (MainActivity.kt), qui lance l'application sur la page demandée.
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:material_ui/material_ui.dart';

import '../core/phone_bubble.dart';
import '../theme.dart';
import 'bee.dart';

const _channel = MethodChannel('corabeille/bulle');

Future<void> _openApp(String page) async {
  try {
    await _channel.invokeMethod('ouvrir', {'page': page});
  } catch (_) {}
}

class PhoneBubbleOverlay extends StatefulWidget {
  const PhoneBubbleOverlay({super.key});
  @override
  State<PhoneBubbleOverlay> createState() => _PhoneBubbleOverlayState();
}

class _PhoneBubbleOverlayState extends State<PhoneBubbleOverlay> {
  bool _open = false;

  bool get _fr =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';

  Future<void> _toggle() async {
    final next = !_open;
    await FlutterOverlayWindow.resizeOverlay(
      next ? 240 : kBubbleSize,
      next ? 280 : kBubbleSize,
      !next,
    );
    if (mounted) setState(() => _open = next);
  }

  Future<void> _go(String page) async {
    await _toggle();
    await _openApp(page);
  }

  @override
  Widget build(BuildContext context) {
    final bee = Semantics(button: true, label: _fr ? 'Raccourcis CORABEILLE' : 'CORABEILLE shortcuts', child: GestureDetector(
      onTap: _toggle,
      child: Container(
        width: kBubbleSize.toDouble(),
        height: kBubbleSize.toDouble(),
        decoration: BoxDecoration(
          color: Brand.black,
          shape: BoxShape.circle,
          border: Border.all(color: Brand.gold, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 8, color: Color(0x66000000))],
        ),
        padding: const EdgeInsets.all(10),
        child: const BeeMark(size: 40),
      ),
    ));
    if (!_open) return Material(color: Colors.transparent, child: Center(child: bee));
    Widget item(IconData icon, String label, VoidCallback onTap, {bool red = false}) =>
        ListTile(
          dense: true,
          leading: Icon(icon, color: red ? Colors.redAccent : Brand.gold),
          title: Text(label, style: const TextStyle(color: Colors.white)),
          onTap: onTap,
        );
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: Brand.black,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: Brand.gold, width: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SizedBox(width: 12),
                const BeeMark(size: 28),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'CORABEILLE',
                    style: TextStyle(color: Brand.gold, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: _fr ? 'Fermer' : 'Close',
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: _toggle,
                ),
              ],
            ),
            item(Icons.open_in_new, _fr ? 'Ouvrir CORABEILLE' : 'Open CORABEILLE', () => _go('fil')),
            item(Icons.mic, _fr ? 'Commande vocale' : 'Voice command', () => _go('voix')),
            item(Icons.qr_code_scanner, _fr ? 'Scanner un code' : 'Scan a code', () => _go('scanner')),
            item(
              Icons.emergency,
              _fr ? 'Urgence abeilles' : 'Bee emergency',
              () => _go('urgence'),
              red: true,
            ),
            item(
              Icons.visibility_off,
              _fr ? 'Masquer la bulle' : 'Hide the bubble',
              () => FlutterOverlayWindow.closeOverlay(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Application minimale du moteur de la bulle.
class PhoneBubbleApp extends StatelessWidget {
  const PhoneBubbleApp({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
    debugShowCheckedModeBanner: false,
    color: Colors.transparent,
    home: PhoneBubbleOverlay(),
  );
}
