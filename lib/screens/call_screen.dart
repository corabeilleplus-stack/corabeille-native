// Appel vidéo dans l'application (Daily, comme le site : videoCallJoin donne le salon et un jeton
// personnel ; videoCallClose termine). Vidéo de l'autre personne en grand, la sienne en petit,
// micro, caméra, changer de caméra, raccrocher. Sur ordinateur (pas de module Daily), l'appel
// s'ouvre sur le site dans le navigateur.
import 'dart:async';

import 'package:daily_flutter/daily_flutter.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/calls.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'staff_space.dart' show openOnSite;

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.id});
  final String id;
  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  CallClient? _client;
  StreamSubscription<Event>? _events;
  final _remote = VideoViewController();
  final _local = VideoViewController();
  Object? _error;
  bool _joining = true;
  bool _ended = false;
  bool _mic = true;
  bool _cam = true;
  bool _front = true;
  bool _alone = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_client == null && _error == null && _joining) unawaited(_join());
  }

  Future<void> _join() async {
    final api = AppScope.of(context).api;
    if (!callsSupported) {
      // Ordinateur : l'appel se fait sur le site.
      await openOnSite('/appel/${widget.id}');
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    try {
      final d = await api.fn('videoCallJoin', {'id': widget.id});
      final m = d is Map ? d : const {};
      final url = Uri.tryParse('${m['room_url'] ?? ''}');
      if (url == null || !url.hasScheme) throw ApiError(500);
      final client = await CallClient.create();
      _client = client;
      _events = client.events.listen((_) => _refresh());
      await client.join(url: url, token: m['token'] as String?);
      try {
        await FlutterCallkitIncoming.setCallConnected(widget.id);
      } catch (_) {}
      _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  void _refresh() {
    final c = _client;
    if (c == null || !mounted) return;
    final p = c.participants;
    unawaited(_local.setTrack(_cam ? p.local.media?.camera.track : null));
    final others = p.remote.values.toList();
    unawaited(_remote.setTrack(others.isEmpty ? null : others.first.media?.camera.track));
    setState(() => _alone = others.isEmpty);
  }

  Future<void> _toggleMic() async {
    _mic = !_mic;
    await _client?.setInputsEnabled(microphone: _mic);
    _refresh();
  }

  Future<void> _toggleCam() async {
    _cam = !_cam;
    await _client?.setInputsEnabled(camera: _cam);
    _refresh();
  }

  Future<void> _flip() async {
    _front = !_front;
    await _client?.setCameraFacingMode(
      facingMode: _front ? MediaTrackFacingMode.user : MediaTrackFacingMode.environment,
    );
  }

  Future<void> _hangUp() async {
    if (_ended) return;
    _ended = true;
    final api = AppScope.of(context).api;
    final nav = Navigator.of(context);
    try {
      await _client?.leave();
    } catch (_) {}
    unawaited(
      api.fn('videoCallClose', {'id': widget.id, 'status': 'ended'}).catchError((_) => null),
    );
    try {
      await FlutterCallkitIncoming.endCall(widget.id);
    } catch (_) {}
    if (mounted) nav.maybePop();
  }

  @override
  void dispose() {
    _events?.cancel();
    final c = _client;
    if (c != null && !_ended) unawaited(c.leave().catchError((_) {}));
    _remote.dispose();
    _local.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return PopScope(
      canPop: _ended || _client == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_hangUp());
      },
      child: Scaffold(
        backgroundColor: Brand.black,
        body: SafeArea(
          child: _error != null
              ? Center(child: ErrorState(_error!, onRetry: () {
                  setState(() {
                    _error = null;
                    _joining = true;
                  });
                  unawaited(_join());
                }))
              : Stack(
                  children: [
                    Positioned.fill(
                      child: _alone
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircularProgressIndicator(color: Brand.gold),
                                  const SizedBox(height: 16),
                                  Text(
                                    _joining ? s.t('callJoining') : s.t('callWaiting'),
                                    key: const Key('call-waiting'),
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            )
                          : VideoView(controller: _remote, fit: VideoViewFit.cover),
                    ),
                    if (_cam && _client != null)
                      Positioned(
                        right: 12,
                        top: 12,
                        width: 110,
                        height: 160,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.m),
                          child: VideoView(controller: _local, fit: VideoViewFit.cover),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 24,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _Round(
                            key: const Key('call-mic'),
                            icon: _mic ? Icons.mic : Icons.mic_off,
                            label: s.t(_mic ? 'callMute' : 'callUnmute'),
                            onTap: _toggleMic,
                          ),
                          _Round(
                            key: const Key('call-cam'),
                            icon: _cam ? Icons.videocam : Icons.videocam_off,
                            label: s.t(_cam ? 'callCamOff' : 'callCamOn'),
                            onTap: _toggleCam,
                          ),
                          _Round(
                            key: const Key('call-flip'),
                            icon: Icons.cameraswitch,
                            label: s.t('callFlip'),
                            onTap: _flip,
                          ),
                          _Round(
                            key: const Key('call-hangup'),
                            icon: Icons.call_end,
                            label: s.t('callHangUp'),
                            red: true,
                            onTap: _hangUp,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.red = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool red;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: red ? Colors.red : Colors.white24,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Icon(icon, color: Colors.white, size: 28),
        ),
      ),
    ),
  );
}

/// Lancer un appel vidéo avec l'équipe (livreur, technicien terrain), comme sur le site.
Future<void> startTeamCall(BuildContext context, String callContext) async {
  final api = AppScope.of(context).api;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final nav = Navigator.of(context);
  try {
    final d = await api.fn('videoCallStart', {'context': callContext});
    final id = '${(d is Map ? d : const {})['id'] ?? ''}';
    if (id.isEmpty) throw ApiError(500);
    await nav.push(MaterialPageRoute<void>(builder: (_) => CallScreen(id: id)));
  } catch (e) {
    if (context.mounted) {
      messenger?.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }
}

/// Bouton « Appel vidéo avec l'équipe ».
class TeamCallButton extends StatelessWidget {
  const TeamCallButton({super.key, required this.callContext});
  final String callContext;
  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('team-call'),
    tooltip: S.of(context).t('callTeam'),
    icon: const Icon(Icons.video_call),
    onPressed: () => startTeamCall(context, callContext),
  );
}
