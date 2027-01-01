// Miellerie, mise en stock : un pot entre dans le stock de la boutique quand son étiquette de vente
// est posée et scannée (propriétaire, 01/01/2027). Le poste garde les scans sans Internet et les
// envoie au retour du réseau ; un pot scanné deux fois ne compte qu'une fois.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/capabilities.dart';
import '../core/haptics.dart';
import '../core/poste.dart';
import '../core/scan_target.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'miellerie_forms.dart';

class JarScanPage extends StatefulWidget {
  const JarScanPage({super.key});

  /// Les essais n'ont pas de caméra.
  static bool debugNoCamera = false;

  @override
  State<JarScanPage> createState() => _JarScanPageState();
}

class _JarScanPageState extends State<JarScanPage> {
  final _typed = TextEditingController();
  final _focus = FocusNode();
  MobileScannerController? _cam;
  bool _busy = false;
  bool _ok = true;
  String? _message;
  Map<String, dynamic>? _lot;

  /// Une étiquette restée devant la caméra n'est pas relue en boucle.
  String? _last;
  DateTime _lastAt = DateTime(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cam == null && DeviceCaps.of(context).cameraScan && !JarScanPage.debugNoCamera) {
      _cam = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
    }
  }

  @override
  void dispose() {
    unawaited(_cam?.dispose());
    _typed.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _seen(BarcodeCapture c) {
    final codes = [for (final b in c.barcodes) if ((b.rawValue ?? '').isNotEmpty) b.rawValue!];
    // Deux pots dans l'image : on attend qu'il n'en reste qu'un.
    if (_busy || codes.length != 1) return;
    if (codes.single == _last && DateTime.now().difference(_lastAt) < const Duration(seconds: 3)) {
      _lastAt = DateTime.now();
      return;
    }
    unawaited(_send(codes.single));
  }

  Future<void> _type() async {
    final v = _typed.text.trim();
    if (v.isEmpty || _busy) return;
    await _send(isValidSerial(v) ? normalizeSerial(v) : v);
    if (!mounted) return;
    if (_ok) _typed.clear();
    // Une douchette ou le clavier enchaîne sur le pot suivant.
    _focus.requestFocus();
  }

  Future<void> _send(String code) async {
    setState(() => _busy = true);
    poste.touch();
    try {
      final r = await poste.ask('/v1/scans', {'code': code});
      if (!mounted) return;
      Haptics.success(context);
      setState(() {
        _ok = true;
        _lot = r;
        _message = S.of(context).t(r['deja'] == true ? 'mi_scanTwice' : 'mi_scanOk', {'n': formatSerial('${r['serie']}')});
      });
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      setState(() {
        _ok = false;
        _message = posteError(context, e);
      });
    } finally {
      _last = code;
      _lastAt = DateTime.now();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final cam = _cam;
    final lot = _lot;
    final done = lot?['scannes'], total = lot?['total'];
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_a_scan'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.t('mi_scanHelp')),
          const SizedBox(height: 12),
          if (cam != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 300,
                child: MobileScanner(
                  controller: cam,
                  onDetect: _seen,
                  errorBuilder: (context, _) => ColoredBox(
                    color: Colors.black,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(s.t('scanCameraError'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_message case final m?)
            Semantics(
              liveRegion: true,
              child: Container(
                key: const Key('mi-scan-result'),
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: toneColor(context, _ok ? Tone.ok : Tone.bad),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  Icon(_ok ? Icons.check_circle : Icons.error, size: 32),
                  const SizedBox(width: 12),
                  Expanded(child: Text(m, style: t.titleMedium)),
                ]),
              ),
            ),
          if (lot != null) ...[
            const SizedBox(height: 16),
            Text(s.t('mi_scanCount', {'done': '$done', 'total': '$total', 'lot': '${lot['lot']}'}), style: t.headlineSmall),
            if (done == total) Text(s.t('mi_scanAllDone')),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const Key('mi-scan-code'),
            controller: _typed,
            focusNode: _focus,
            autofocus: cam == null,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: s.t('mi_scanType'),
              suffixIcon: IconButton(
                key: const Key('mi-scan-send'),
                tooltip: s.t('mi_scanSend'),
                onPressed: _busy ? null : () => unawaited(_type()),
                icon: const Icon(Icons.check),
              ),
            ),
            onChanged: (_) => poste.touch(),
            onSubmitted: (_) => unawaited(_type()),
          ),
        ],
      ),
    );
  }
}
