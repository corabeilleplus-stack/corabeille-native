// Diffuser un direct avec la caméra et le micro de cet appareil (téléphone, tablette), dans
// l'application : plus de renvoi vers la page caméra du site. L'entrée du direct (`studioIngest`,
// équipe des directs, le serveur vérifie) est lue par l'application et n'est jamais affichée ;
// l'envoi part en RTMPS (enregistré et relayé par Cloudflare), voir lib/core/live_publisher.dart.
// Si aucun moteur ne démarre sur l'appareil, la page caméra du site reste proposée en secours.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/live_publisher.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

class LiveCameraScreen extends StatefulWidget {
  const LiveCameraScreen({super.key, required this.streamId, this.profile = 'mobile', this.askPermissions = true});
  final String streamId;
  final String profile;

  /// Faux dans les essais (pas de fenêtre d'autorisation).
  final bool askPermissions;

  @override
  State<LiveCameraScreen> createState() => _LiveCameraScreenState();
}

class _LiveCameraScreenState extends State<LiveCameraScreen> with WidgetsBindingObserver {
  LivePublisher? _p;
  String? _problem;
  bool _noEngine = false;
  bool _started = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_open());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Application cachée : le direct s'arrête proprement (la caméra est rendue au système).
    if (state == AppLifecycleState.paused && _p?.state.value == LiveState.live) {
      unawaited(_p?.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_p?.dispose());
    super.dispose();
  }

  Future<void> _open() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    if (widget.askPermissions) {
      final r = await [Permission.camera, Permission.microphone].request();
      if (r.values.any((v) => !v.isGranted)) {
        if (mounted) setState(() => _problem = s.t('lc_permission'));
        return;
      }
    }
    try {
      final k = jsonMap(await api.fn('studioIngest', {'id': widget.streamId}));
      final p = await LivePublisher.open(
        LiveQuality.of(widget.profile),
        '${k['rtmps_url'] ?? ''}',
        '${k['rtmps_key'] ?? ''}',
      );
      if (!mounted) {
        await p?.dispose();
        return;
      }
      setState(() {
        _p = p;
        _noEngine = p == null;
        if (p == null) _problem = s.t('lc_noEngine');
      });
    } catch (e) {
      if (mounted) setState(() => _problem = errorText(context, e));
    }
  }

  Future<void> _toggle() async {
    final p = _p;
    if (p == null || _busy) return;
    setState(() => _busy = true);
    try {
      if (p.state.value == LiveState.live || p.state.value == LiveState.connecting) {
        await p.stop();
      } else {
        await p.start();
      }
    } catch (_) {
      // L'erreur est montrée par p.error.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _siteCamera() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('studioCameraLink', {'id': widget.streamId}));
      final url = '${r['url'] ?? ''}';
      if (url.startsWith('https://')) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = _p;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(s.t('lc_title')),
      ),
      body: p == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _problem == null
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_problem!,
                              key: const Key('lc-problem'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white)),
                          if (_noEngine) ...[
                            const SizedBox(height: 16),
                            OutlinedButton(
                              key: const Key('lc-site'),
                              onPressed: _siteCamera,
                              style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                              child: Text(s.t('lc_site')),
                            ),
                          ],
                        ],
                      ),
              ),
            )
          : Stack(
              children: [
                Positioned.fill(child: p.preview()),
                Positioned(
                  top: 12,
                  left: 12,
                  child: ValueListenableBuilder<LiveState>(
                    valueListenable: p.state,
                    builder: (_, st, _) => Container(
                      key: const Key('lc-state'),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: st == LiveState.live ? Status.dangerFill : Colors.black54,
                        borderRadius: BorderRadius.circular(Radii.s),
                      ),
                      child: Text(
                        s.t('lc_state_${st.name}'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<String?>(
                          valueListenable: p.error,
                          builder: (_, e, _) => e == null
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(s.t('lc_failed'),
                                      key: const Key('lc-error'), style: const TextStyle(color: Colors.white)),
                                ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton.filledTonal(
                              key: const Key('lc-switch'),
                              tooltip: s.t('lc_switch'),
                              onPressed: () => p.switchCamera(),
                              icon: const Icon(Icons.cameraswitch),
                            ),
                            ValueListenableBuilder<LiveState>(
                              valueListenable: p.state,
                              builder: (_, st, _) {
                                final on = st == LiveState.live || st == LiveState.connecting;
                                return FilledButton.icon(
                                  key: const Key('lc-go'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: on ? Status.dangerFill : null,
                                    minimumSize: const Size(160, 52),
                                  ),
                                  onPressed: _busy ? null : _toggle,
                                  icon: Icon(on ? Icons.stop : Icons.sensors),
                                  label: Text(on ? s.t('lc_stop') : s.t('lc_start')),
                                );
                              },
                            ),
                            ValueListenableBuilder<bool>(
                              valueListenable: p.muted,
                              builder: (_, m, _) => IconButton.filledTonal(
                                key: const Key('lc-mute'),
                                tooltip: m ? s.t('lc_unmute') : s.t('lc_mute'),
                                onPressed: () => p.setMuted(!m),
                                icon: Icon(m ? Icons.mic_off : Icons.mic),
                              ),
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
