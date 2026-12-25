// Directs et rediffusions dans l'application (propriétaire, 09/12/2026 : « pop image pour les
// live et lecture de vidéo »). Mêmes fonctions et mêmes droits que la page Directs du site
// (directsProgram, directWatch, liveFeed, liveCommentPost) : le serveur décide qui peut regarder
// (ls_can_watch : public, membres, inscrits à la formation) et remet un flux signé de courte
// durée. Lecture dans le lecteur du téléphone, image flottante (Android 8+) en quittant
// l'application ou avec le bouton, commentaires en direct.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/live_sync.dart';
import '../core/pip.dart';
import '../models.dart';
import 'live_interact.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import 'catalogue_screen.dart' show CatalogueList;
import 'org_events.dart' show OrgEventsTab;

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v');

/// Étiquette d'un direct : en direct, programmé, rediffusion.
String liveBadge(S s, Map<String, dynamic> item) {
  switch ('${item['status']}') {
    case 'live':
      return s.t('liveNow');
    case 'ended':
      return item['has_replay'] == true ? s.t('liveReplay') : s.t('liveEnded');
    default:
      return s.t('liveScheduled');
  }
}

class LivesScreen extends StatelessWidget {
  const LivesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('lives')),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: s.t('liveVideos')),
              Tab(text: s.t('events')),
              Tab(text: s.t('oe_tab')),
              Tab(text: s.t('trainings')),
              Tab(text: s.t('articles')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            LiveProgramList(),
            CatalogueList(type: ContentType.evenements),
            OrgEventsTab(),
            CatalogueList(type: ContentType.formations),
            CatalogueList(type: ContentType.articles),
          ],
        ),
      ),
    );
  }
}

class LiveProgramList extends StatefulWidget {
  const LiveProgramList({super.key});
  @override
  State<LiveProgramList> createState() => _LiveProgramListState();
}

class _LiveProgramListState extends State<LiveProgramList>
    with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _started = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('directsProgram'));
      if (mounted) setState(() => _items = jsonList(d['items']));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [EmptyState(s.t('liveNone'), icon: Icons.videocam_off_outlined)])
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _LiveCard(
                item: items[i],
                onTap: () => context.push('/direct/${items[i]['id']}'),
              ),
            ),
    );
  }
}

class _LiveCard extends StatelessWidget {
  const _LiveCard({required this.item, required this.onTap});
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final live = item['status'] == 'live';
    final when = _date(item['started_at']) ?? _date(item['scheduled_at']);
    final cover = '${item['cover_url'] ?? ''}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('live-${item['id']}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cover.startsWith('https://'))
                    NetImage(cover)
                  else
                    const ColoredBox(
                      color: Brand.ink,
                      child: Icon(Icons.play_circle_outline, size: 56, color: Brand.gold),
                    ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: live ? const Color(0xFFC62828) : Brand.ink.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text(
                          liveBadge(s, item),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              title: Text('${item['title'] ?? ''}'),
              subtitle: when == null ? null : Text(dateTime(context, when)),
              trailing: item['can_watch'] == true
                  ? const Icon(Icons.play_arrow)
                  : const Icon(Icons.lock_outline),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lecture d'un direct ou d'une rediffusion.
class LiveWatchScreen extends StatefulWidget {
  const LiveWatchScreen({super.key, required this.id});
  final String id;
  @override
  State<LiveWatchScreen> createState() => _LiveWatchScreenState();
}

class _LiveWatchScreenState extends State<LiveWatchScreen> {
  Map<String, dynamic>? _data;
  Object? _error;
  VideoPlayerController? _video;
  bool _videoFailed = false;
  bool _pipPossible = false;
  final _comments = <Map<String, dynamic>>[];
  int _after = 0;
  Timer? _poll;
  bool _started = false;
  final _input = TextEditingController();
  bool _sending = false;
  // Fil du direct : ma place (invitation, demande), producteur présenté, épinglé, boutons.
  Map<String, dynamic> _meta = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      unawaited(Pip.instance.possible().then((v) {
        if (mounted) setState(() => _pipPossible = v);
      }));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(Pip.instance.auto(false));
    _video?.removeListener(_onVideo);
    unawaited(_video?.dispose());
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('directWatch', {'id': widget.id}));
      if (!mounted) return;
      setState(() => _data = d);
      final hls = '${jsonMap(d['player'])['hls'] ?? ''}';
      if (hls.startsWith('https://')) await _play(hls);
      if (d['can_watch'] != true && mounted && AppScope.of(context).auth.signedIn) unawaited(_feed());
      if (d['can_watch'] == true) {
        unawaited(_feed());
        _poll = Timer.periodic(const Duration(seconds: 6), (_) {
          if (appInForeground()) unawaited(_feed());
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _play(String url) async {
    final c = VideoPlayerController.networkUrl(
      Uri.parse(url),
      formatHint: VideoFormat.hls,
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
    );
    _video = c;
    try {
      await c.initialize();
      c.addListener(_onVideo);
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _videoFailed = true);
      return;
    }
    if (mounted) setState(() {});
  }

  bool _autoOn = false;
  void _onVideo() {
    final c = _video;
    if (c == null) return;
    final playing = c.value.isPlaying;
    if (playing != _autoOn) {
      _autoOn = playing;
      final size = c.value.size;
      unawaited(Pip.instance.auto(
        playing,
        width: size.width > 0 ? size.width.round() : 16,
        height: size.height > 0 ? size.height.round() : 9,
      ));
    }
  }

  Future<void> _feed() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('liveFeed', {
        'id': widget.id,
        if (_after > 0) 'after': _after,
      }));
      if (!mounted || d['ready'] != true) return;
      setState(() => _meta = d);
      final rows = jsonList(d['comments']);
      if (rows.isEmpty) return;
      setState(() {
        final known = {for (final c in _comments) c['id']};
        _comments.addAll(rows.where((c) => !known.contains(c['id'])));
        for (final c in rows) {
          final id = c['id'] is num ? (c['id'] as num).toInt() : 0;
          if (id > _after) _after = id;
        }
      });
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await AppScope.of(context).api.fn('liveCommentPost', {'id': widget.id, 'body': text});
      _input.clear();
      await _feed();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _player(BuildContext context) {
    final c = _video;
    final s = S.of(context);
    if (c == null || !c.value.isInitialized) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Colors.black,
          child: Center(
            child: _videoFailed
                ? Text(s.t('liveVideoError'), style: const TextStyle(color: Colors.white))
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }
    final ratio = c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9;
    return AspectRatio(
      aspectRatio: ratio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Colors.black, child: VideoPlayer(c)),
          ValueListenableBuilder<bool>(
            valueListenable: Pip.instance.active,
            builder: (_, inPip, _) => inPip
                ? const SizedBox.shrink()
                : _Controls(
                    controller: c,
                    live: jsonMap(_data?['player'])['live'] == true,
                    pip: _pipPossible ? () => Pip.instance.enter() : null,
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    // Image flottante : seule la vidéo est montrée dans la petite fenêtre.
    return ValueListenableBuilder<bool>(
      valueListenable: Pip.instance.active,
      builder: (context, inPip, _) {
        if (inPip && _video != null) {
          return ColoredBox(color: Colors.black, child: Center(child: _player(context)));
        }
        return Scaffold(
          appBar: AppBar(title: Text('${jsonMap(_data?['stream'])['title'] ?? s.t('lives')}')),
          body: _body(context),
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final stream = jsonMap(d['stream']);
    if (d['can_watch'] != true) {
      final reason = '${d['reason'] ?? 'login'}';
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          EmptyState(
            reason == 'replay_expired'
                ? s.t('liveReplayExpired')
                : reason == 'registration'
                    ? s.t('liveRegistration')
                    : s.t('liveLogin'),
            icon: Icons.lock_outline,
          ),
          if (reason == 'login' && AppScope.of(context).auth.signedIn)
            LiveAccessRequest(id: widget.id, me: jsonList(_meta['me']), onChanged: _feed)
          else if (reason == 'login')
            FilledButton(
              onPressed: () => context.go('/moi'),
              child: Text(s.t('login')),
            ),
          // Direct réservé aux inscrits : la fiche de la formation ou de l'évènement, dans
          // l'application.
          if (reason == 'registration' && (stream['formation_id'] ?? stream['evenement_id']) != null)
            FilledButton.icon(
              key: const Key('live-see-offer'),
              onPressed: () => context.push(
                stream['formation_id'] != null
                    ? '/fiche/formations/${Uri.encodeComponent('${stream['formation_id']}')}'
                    : '/fiche/evenements/${Uri.encodeComponent('${stream['evenement_id']}')}',
              ),
              icon: const Icon(Icons.how_to_reg),
              label: Text(s.t(stream['formation_id'] != null ? 'liveSeeFormation' : 'liveSeeEvent')),
            ),
        ],
      );
    }
    final hasVideo = jsonMap(d['player'])['hls'] != null;
    final canPost = AppScope.of(context).auth.signedIn && stream['comments_mode'] != 'off';
    return Column(
      children: [
        if (hasVideo)
          _player(context)
        else
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: Brand.ink,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    stream['status'] == 'scheduled'
                        ? '${s.t('liveScheduled')} — ${dateTime(context, _date(stream['scheduled_at']))}'
                        : s.t('liveNotStarted'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if ('${stream['description'] ?? ''}'.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('${stream['description']}'),
                ),
              LiveParticipation(
                id: widget.id,
                me: jsonList(_meta['me']),
                joinMode: '${_meta['join_mode'] ?? stream['join_mode'] ?? 'request'}',
                signedIn: AppScope.of(context).auth.signedIn,
                onChanged: _feed,
              ),
              if (_meta['current_producer'] is Map) CurrentProducerCard(producer: jsonMap(_meta['current_producer'])),
              LiveHighlights(
                pinned: _meta['pinned'] is Map ? jsonMap(_meta['pinned']) : null,
                buttons: jsonList(_meta['buttons']),
              ),
              const SizedBox(height: 8),
              Text(s.t('liveComments'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (_comments.isEmpty) Text(s.t('liveNoComments')),
              for (final c in _comments)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c['author_name'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${c['body'] ?? ''}'),
                ),
            ],
          ),
        ),
        if (canPost)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('live-comment'),
                      controller: _input,
                      maxLength: 300,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: s.t('liveWrite'),
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send),
                    tooltip: s.t('liveSend'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.controller, required this.live, this.pip});
  final VideoPlayerController controller;
  final bool live;
  final VoidCallback? pip;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, v, _) => Stack(
        children: [
          Center(
            child: IconButton.filled(
              iconSize: 40,
              tooltip: v.isPlaying ? s.t('livePause') : s.t('livePlay'),
              onPressed: () => v.isPlaying ? controller.pause() : controller.play(),
              icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
            ),
          ),
          if (live)
            Positioned(
              left: 8,
              top: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFC62828),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(s.t('liveNow'), style: const TextStyle(color: Colors.white)),
                ),
              ),
            ),
          if (pip != null)
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                key: const Key('live-pip'),
                tooltip: s.t('livePip'),
                color: Colors.white,
                onPressed: pip,
                icon: const Icon(Icons.picture_in_picture_alt),
              ),
            ),
          if (!live)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(playedColor: Brand.gold),
              ),
            ),
        ],
      ),
    );
  }
}
