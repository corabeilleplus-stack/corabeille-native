// Scanner CORABEILLE : ouvert depuis l'application, le widget, l'appui long sur l'icône, la
// bulle ou la commande vocale. La caméra lit le code et l'application ouvre ce qu'il faut
// (lib/core/scan_target.dart) ; un code peut aussi être saisi à la main.
import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData, HapticFeedback;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/scan_target.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'staff_space.dart' show openOnSite;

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
  bool _busy = false;
  String? _role;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.camera) {
      _cam = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode, BarcodeFormat.dataMatrix, BarcodeFormat.code128],
      );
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
    _manual.dispose();
    super.dispose();
  }

  Future<void> handle(String raw) async {
    if (_busy) return;
    _busy = true;
    try {
      final target = understandScan(raw, role: _role);
      await _act(target);
    } finally {
      _busy = false;
    }
  }

  Future<void> _act(ScanTarget t) async {
    final s = S.of(context);
    switch (t.kind) {
      case ScanKind.route:
        unawaited(HapticFeedback.mediumImpact());
        context.pushReplacement(t.value);
      case ScanKind.site:
        await _sheet(
          title: s.t('scanSiteTitle'),
          body: t.value,
          action: s.t('openOnSite'),
          onAction: () async {
            final u = Uri.parse(t.value);
            await openOnSite(u.hasQuery ? '${u.path}?${u.query}' : u.path);
          },
        );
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
                ? const ColoredBox(color: Colors.black)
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
                  Text(s.t('scanHelp'), style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('scan-manual'),
                          controller: _manual,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(hintText: s.t('scanManual')),
                          onSubmitted: handle,
                        ),
                      ),
                      IconButton.filled(
                        key: const Key('scan-go'),
                        tooltip: s.t('scanGo'),
                        onPressed: () => handle(_manual.text),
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
