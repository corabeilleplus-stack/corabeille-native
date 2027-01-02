// Plateau d'un direct (Daily, propriétaire 14/12/2026). L'animateur, les co-animateurs, les
// invités à l'écran et les producteurs du programme se retrouvent dans un salon privé
// (liveStageJoin : rôle vérifié par le serveur, jeton personnel). L'équipe des directs envoie
// l'image assemblée dans le direct et choisit la mise en page (liveStageBroadcast) : grille,
// orateur actif, une personne à l'image, format vertical. L'adresse d'entrée du direct reste sur
// le serveur. Téléphone et tablette seulement (module Daily) ; aucun renvoi vers le site.
import 'dart:async';

import 'package:daily_flutter/daily_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api.dart';
import '../core/calls.dart';
import '../core/json.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

class LiveStageScreen extends StatefulWidget {
  const LiveStageScreen({super.key, required this.streamId});
  final String streamId;
  @override
  State<LiveStageScreen> createState() => _LiveStageScreenState();
}

class _Tile {
  _Tile(this.id);
  final String id;
  final controller = VideoViewController();
  String name = '';
  bool local = false;
  bool camOff = true;
  bool micOff = true;
}

class _LiveStageScreenState extends State<LiveStageScreen> {
  CallClient? _client;
  StreamSubscription<Event>? _events;
  final _tiles = <String, _Tile>{};
  Map<String, dynamic>? _info;
  Object? _error;
  bool _joining = true;
  bool _left = false;
  bool _mic = true;
  bool _cam = true;
  bool _front = true;
  bool _busy = false;
  bool _broadcasting = false;
  String _layout = 'grid';
  String? _single;
  bool _started = false;

  bool get _host => _info?['role'] == 'host';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_join());
    }
  }

  Future<void> _join() async {
    if (!callsSupported) {
      setState(() => _joining = false);
      return;
    }
    final api = AppScope.of(context).api;
    try {
      await [Permission.camera, Permission.microphone].request();
      final d = jsonMap(await api.fn('liveStageJoin', {'id': widget.streamId}));
      final url = Uri.tryParse('${d['room_url'] ?? ''}');
      if (url == null || !url.hasScheme) throw ApiError(500);
      if (!mounted) return;
      setState(() => _info = d);
      final client = await CallClient.create();
      _client = client;
      _events = client.events.listen((_) => _refresh());
      await client.join(url: url, token: d['token'] as String?);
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
    final all = [p.local, ...p.remote.values];
    final seen = <String>{};
    for (final x in all) {
      final id = x.id.id;
      seen.add(id);
      final t = _tiles.putIfAbsent(id, () => _Tile(id));
      t.local = x.info.isLocal;
      t.name = (x.info.username ?? '').trim();
      t.camOff = x.isCameraMuted;
      t.micOff = x.isMicrophoneMuted;
      unawaited(t.controller.setTrack(t.camOff ? null : x.media?.camera.track));
    }
    for (final gone in _tiles.keys.where((k) => !seen.contains(k)).toList()) {
      _tiles.remove(gone)?.controller.dispose();
    }
    setState(() {});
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
    await _client?.setCameraFacingMode(facingMode: _front ? MediaTrackFacingMode.user : MediaTrackFacingMode.environment);
  }

  Future<void> _broadcast(String action, {String? layout, String? session}) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('liveStageBroadcast', {
        'id': widget.streamId,
        'action': action,
        'layout': ?layout,
        'session_id': ?session,
      }));
      if (!mounted) return;
      setState(() {
        _broadcasting = r['broadcasting'] == true;
        if (layout != null) _layout = layout;
        _single = layout == 'single' ? session : null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(s.t(action == 'start' ? 'stg_started' : action == 'stop' ? 'stg_stopped' : 'stg_layoutDone')),
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('stg_startTitle')),
        content: Text(s.t('stg_startBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('stg-start-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('stg_start'))),
        ],
      ),
    );
    if (ok == true && mounted) await _broadcast('start', layout: _layout);
  }

  Future<void> _leave() async {
    if (_left) return;
    _left = true;
    final nav = Navigator.of(context);
    try {
      await _client?.leave();
    } catch (_) {}
    if (mounted) nav.maybePop();
  }

  @override
  void dispose() {
    _events?.cancel();
    final c = _client;
    if (c != null && !_left) unawaited(c.leave().catchError((_) {}));
    for (final t in _tiles.values) {
      t.controller.dispose();
    }
    super.dispose();
  }

  Widget _tile(BuildContext context, _Tile t) {
    final s = S.of(context);
    final onAir = _broadcasting && (_layout != 'single' || _single == t.id);
    return Material(
      key: Key('stg-tile-${t.local ? 'me' : t.id}'),
      color: Brand.ink,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(Radii.m),
      child: InkWell(
        onTap: _host && !_busy
            ? () => _broadcasting
                ? _broadcast('layout', layout: 'single', session: t.id)
                : setState(() => (_layout = 'single', _single = t.id))
            : null,
        child: Stack(fit: StackFit.expand, children: [
          if (t.camOff)
            Center(child: Icon(Icons.person, size: 56, color: Colors.white.withValues(alpha: 0.6)))
          else
            VideoView(controller: t.controller, fit: VideoViewFit.cover),
          Positioned(
            left: 8,
            bottom: 8,
            right: 8,
            child: Row(children: [
              if (t.micOff) const Icon(Icons.mic_off, color: Colors.white, size: 16),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  t.local ? s.t('stg_me') : (t.name.isEmpty ? s.t('stg_guest') : t.name),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, shadows: [Shadow(blurRadius: 4)]),
                ),
              ),
            ]),
          ),
          if (onAir || (_layout == 'single' && _single == t.id))
            Positioned(
              top: 8,
              left: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(color: onAir ? Colors.red : Colors.black54, borderRadius: BorderRadius.circular(Radii.s)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(onAir ? s.t('stg_onAir') : s.t('stg_chosen'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _round(String key, IconData icon, String label, VoidCallback onTap, {bool red = false}) => Semantics(
    button: true,
    label: label,
    child: Tooltip(
      message: label,
      child: Material(
        key: Key(key),
        color: red ? Colors.red : Colors.white24,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(14), child: Icon(icon, color: Colors.white, size: 26)),
        ),
      ),
    ),
  );

  Widget _hostBar(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (!_broadcasting)
          FilledButton.icon(
            key: const Key('stg-start'),
            onPressed: _busy || (_layout == 'single' && _single == null) ? null : _start,
            icon: const Icon(Icons.sensors),
            label: Text(s.t('stg_start')),
          )
        else
          FilledButton.icon(
            key: const Key('stg-stop'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: _busy ? null : () => _broadcast('stop'),
            icon: const Icon(Icons.stop_circle_outlined),
            label: Text(s.t('stg_stop')),
          ),
        for (final l in const ['grid', 'speaker', 'portrait'])
          ChoiceChip(
            key: Key('stg-layout-$l'),
            selected: _layout == l,
            label: Text(s.t('stg_layout_$l')),
            onSelected: _busy
                ? null
                : (_) => _broadcasting ? _broadcast('layout', layout: l) : setState(() => (_layout = l, _single = null)),
          ),
        Text(s.t('stg_tapHint'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final Widget body;
    if (!callsSupported) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EmptyState(s.t('stg_phoneOnly'), icon: Icons.smartphone),
        ),
      );
    } else if (_error != null) {
      body = Center(
        child: ErrorState(_error!, onRetry: () {
          setState(() => (_error = null, _joining = true));
          unawaited(_join());
        }),
      );
    } else if (_joining || _client == null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(color: Brand.gold),
          const SizedBox(height: 12),
          Text(s.t('stg_joining'), style: const TextStyle(color: Colors.white)),
        ]),
      );
    } else {
      final tiles = _tiles.values.toList()..sort((a, b) => a.local == b.local ? a.name.compareTo(b.name) : (a.local ? -1 : 1));
      body = Column(children: [
        if (_host) _hostBar(context),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > c.maxHeight;
            final cols = tiles.length <= 1 ? 1 : (wide ? (tiles.length <= 4 ? 2 : 3) : (tiles.length <= 2 ? 1 : 2));
            return GridView.count(
              padding: const EdgeInsets.all(12),
              crossAxisCount: cols,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: wide ? 16 / 9 : (cols == 1 ? 4 / 3 : 3 / 4),
              children: [for (final t in tiles) _tile(context, t)],
            );
          }),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 4),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _round('stg-mic', _mic ? Icons.mic : Icons.mic_off, s.t(_mic ? 'callMute' : 'callUnmute'), _toggleMic),
              _round('stg-cam', _cam ? Icons.videocam : Icons.videocam_off, s.t(_cam ? 'callCamOff' : 'callCamOn'), _toggleCam),
              _round('stg-flip', Icons.cameraswitch, s.t('callFlip'), _flip),
              _round('stg-leave', Icons.logout, s.t('stg_leave'), _leave, red: true),
            ]),
          ),
        ),
      ]);
    }
    return PopScope(
      canPop: _left || _client == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        backgroundColor: Brand.black,
        appBar: AppBar(
          backgroundColor: Brand.black,
          foregroundColor: Colors.white,
          title: Text('${jsonMap(_info?['stream'])['title'] ?? s.t('stg_title')}'),
          actions: [
            if (_broadcasting)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(Icons.fiber_manual_record, color: Colors.red),
              ),
          ],
        ),
        body: body,
      ),
    );
  }
}
