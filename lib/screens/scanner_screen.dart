// Scanner CORABEILLE : ouvert depuis l'application, le widget, l'appui long sur l'icône, la
// bulle ou la commande vocale. La caméra lit le code et l'application ouvre ce qu'il faut
// (lib/core/scan_target.dart) ; un code peut aussi être saisi à la main. Sur un ordinateur, pas de
// caméra de scan : douchette (le champ garde la main), caméra branchée là où le système la gère,
// téléphone jumelé ou saisie (lib/core/capabilities.dart).
import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData, HapticFeedback;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/capabilities.dart';
import '../core/nfc_reader.dart';
import '../core/scan_pair.dart';
import '../core/scan_target.dart';
import '../ui/scan_panel.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../core/push.dart' show routeForServerUrl;

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, this.camera = true});

  /// Faux dans les essais (pas de caméra).
  final bool camera;
  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  MobileScannerController? _cam;
  final _manual = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;
  String? _role;
  bool _started = false;
  late DeviceCaps _caps;
  bool _nfc = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _caps = DeviceCaps.of(context);
    if (widget.camera && _caps.cameraScan) {
      _startCamera();
      // Étiquettes des pots et cartes CORABEILLE : NFC lu comme un QR (téléphone, tablette).
      unawaited(() async {
        final on = await NfcReader.instance.start((t) => unawaited(handle(t)));
        if (mounted && on) setState(() => _nfc = true);
      }());
    }
    final scope = AppScope.of(context);
    if (scope.auth.signedIn) {
      unawaited(() async {
        try {
          _role = (await scope.api.me()).role;
        } catch (_) {}
      }());
    }
  }

  @override
  void dispose() {
    unawaited(_cam?.dispose());
    unawaited(NfcReader.instance.stop());
    _manual.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _startCamera() {
    _cam ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode, BarcodeFormat.dataMatrix, BarcodeFormat.code128],
    );
  }

  /// Code tapé ou envoyé par une douchette (qui finit par « Entrée ») : le champ se vide et
  /// garde la main pour le code suivant.
  Future<void> _typed(String raw) async {
    _manual.clear();
    await handle(raw);
    if (mounted && !_caps.cameraScan) _focus.requestFocus();
  }

  Future<void> handle(String raw) async {
    if (_busy) return;
    _busy = true;
    try {
      // Téléphone : QR de jumelage d'un ordinateur, puis envoi des codes à cet ordinateur.
      if (_caps.cameraScan && (parsePair(raw) != null || PairedSender.instance.active)) {
        await _pairing(raw);
        return;
      }
      final target = understandScan(raw, role: _role);
      await _act(target);
    } finally {
      _busy = false;
    }
  }

  Future<void> _pairing(String raw) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (parsePair(raw) != null) {
        await PairedSender.instance.join(api, raw);
        unawaited(HapticFeedback.mediumImpact());
        messenger.showSnackBar(SnackBar(content: Text(s.t('pairJoined'))));
      } else {
        await PairedSender.instance.send(api, raw);
        unawaited(HapticFeedback.mediumImpact());
        messenger.showSnackBar(SnackBar(duration: const Duration(seconds: 1), content: Text(s.t('pairSent'))));
        // La caméra relit le même code tant qu'il est visé : petite pause entre deux envois.
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
    if (mounted) setState(() {});
  }

  Future<void> _act(ScanTarget t) async {
    final s = S.of(context);
    switch (t.kind) {
      case ScanKind.route:
        unawaited(HapticFeedback.mediumImpact());
        context.pushReplacement(t.value);
      case ScanKind.site:
        // Lien de corabeille.com : la page correspondante de l'application (jamais le site).
        unawaited(HapticFeedback.mediumImpact());
        context.pushReplacement(routeForServerUrl(t.value));
      case ScanKind.external:
        await _sheet(
          title: s.t('scanExternalTitle'),
          body: t.value,
          action: s.t('scanOpenLink'),
          onAction: () =>
              launchUrl(Uri.parse(t.value), mode: LaunchMode.externalApplication),
        );
      case ScanKind.staffOnly:
        await _sheet(title: s.t('scanStaffOnly'), body: t.value);
      case ScanKind.ticket:
        await _sheet(title: s.t('scanTicket'), body: t.value);
      case ScanKind.text:
        if (t.value.isEmpty) return;
        await _sheet(title: s.t('scanTextTitle'), body: t.value);
    }
  }

  Future<void> _sheet({
    required String title,
    required String body,
    String? action,
    Future<void> Function()? onAction,
  }) async {
    await _cam?.stop();
    if (!mounted) return;
    final s = S.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(sheet).textTheme.titleMedium),
              const SizedBox(height: 8),
              SelectableText(body),
              const SizedBox(height: 16),
              if (action != null && onAction != null)
                FilledButton(
                  onPressed: () async {
                    Navigator.pop(sheet);
                    await onAction();
                  },
                  child: Text(action),
                ),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: body));
                  if (sheet.mounted) Navigator.pop(sheet);
                },
                child: Text(s.t('scanCopy')),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) await _cam?.start();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cam = _cam;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('scanTitle')),
        actions: [
          if (cam != null)
            IconButton(
              tooltip: s.t('scanTorch'),
              onPressed: () => cam.toggleTorch(),
              icon: const Icon(Icons.flashlight_on_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: cam == null
                ? (_caps.cameraScan
                    ? const ColoredBox(color: Colors.black)
                    : DeskScanPanel(
                        caps: _caps,
                        onExternalCamera: widget.camera ? () => setState(_startCamera) : null,
                        onCode: (c) => unawaited(handle(c)),
                      ))
                : MobileScanner(
                    controller: cam,
                    onDetect: (c) {
                      for (final b in c.barcodes) {
                        final v = b.rawValue;
                        if (v != null && v.isNotEmpty) {
                          unawaited(handle(v));
                          return;
                        }
                      }
                    },
                    errorBuilder: (context, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.t('scanCameraError'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (PairedSender.instance.active)
                    Card(
                      child: ListTile(
                        key: const Key('pair-phone-active'),
                        leading: const Icon(Icons.phonelink_ring),
                        title: Text(s.t('pairPhoneActive')),
                        trailing: TextButton(
                          key: const Key('pair-phone-stop'),
                          onPressed: () => setState(() => PairedSender.instance.stop(AppScope.of(context).api)),
                          child: Text(s.t('pairStop')),
                        ),
                      ),
                    ),
                  if (_caps.cameraScan) Text(s.t(_nfc ? 'scanHelpNfc' : 'scanHelp'), style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('scan-manual'),
                          controller: _manual,
                          focusNode: _focus,
                          autofocus: !_caps.cameraScan,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(hintText: s.t('scanManual')),
                          onSubmitted: _typed,
                        ),
                      ),
                      IconButton.filled(
                        key: const Key('scan-go'),
                        tooltip: s.t('scanGo'),
                        onPressed: () => _typed(_manual.text),
                        icon: const Icon(Icons.arrow_forward),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
