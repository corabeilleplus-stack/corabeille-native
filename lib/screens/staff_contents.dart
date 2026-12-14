// Contenus de la communication, dans l'application (14/12/2026, propriétaire : « la partie
// communication … totalement native ») : même contenu que /admin/contenus du site.
// - Annonces du fil (feedAnnouncementsAdmin, feedAnnounce, feedAnnounceArchive) : titre, texte,
//   image envoyée depuis l'appareil (seau « media »), lien interne et son libellé (les deux ou
//   aucun), épinglée, fin d'affichage.
// - Pages du site « Accueil » et « À propos » (siteContentAdmin, siteContentSave) : mêmes champs
//   que le site, galerie, valeurs, documents, publication.
// Admin et responsable marketing ; le serveur refait chaque contrôle et chaque limite.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/media_field.dart';

const kContentRoles = {'admin', 'marketing_manager'};

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

class ContentsScreen extends StatelessWidget {
  const ContentsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('ct_title')),
          bottom: TabBar(tabs: [
            Tab(icon: const Icon(Icons.campaign_outlined), text: s.t('ct_tab_ann')),
            Tab(icon: const Icon(Icons.home_outlined), text: s.t('ct_tab_home')),
            Tab(icon: const Icon(Icons.info_outline), text: s.t('ct_tab_about')),
          ]),
        ),
        body: const TabBarView(children: [
          _Announcements(),
          _SitePage(slug: 'accueil'),
          _SitePage(slug: 'a_propos'),
        ]),
      ),
    );
  }
}

// ── Annonces du fil ─────────────────────────────────────────────────────────────────────────

class _Announcements extends StatefulWidget {
  const _Announcements();
  @override
  State<_Announcements> createState() => _AnnouncementsState();
}

class _AnnouncementsState extends State<_Announcements> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('feedAnnouncementsAdmin'));
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _new() async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AnnouncementSheet(),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('feedAnnounce', v);
      if (mounted) _snack(context, S.of(context).t('ct_published'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _archive(Map<String, dynamic> a) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.t('ct_archive')),
        content: Text('${a['title'] ?? ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('ct-archive-ok'), onPressed: () => Navigator.pop(d, true), child: Text(s.t('ct_archive'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).api.fn('feedAnnounceArchive', {'id': a['id']});
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['ready'] == false) return Center(child: Text(s.t('ct_notReady')));
    final items = jsonList(d['items']);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('ct-ann-new'),
        onPressed: _new,
        icon: const Icon(Icons.add),
        label: Text(s.t('ct_new')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            Text(s.t('ct_annIntro')),
            const SizedBox(height: 8),
            if (items.isEmpty) EmptyState(s.t('ct_noAnn'), icon: Icons.campaign_outlined),
            AdaptiveCards(children: [
              for (final a in items)
                Card(
                  key: Key('ct-ann-${a['id']}'),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        if (a['pinned'] == true) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.push_pin, size: 18)),
                        Expanded(child: Text('${a['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
                        Chip(label: Text(s.t(a['status'] == 'archived' ? 'ct_archived' : 'ct_online'))),
                      ]),
                      Text('${a['body'] ?? ''}', maxLines: 4, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (a['published_at'] != null) dateTime(context, DateTime.tryParse('${a['published_at']}')),
                          if (a['ends_at'] != null) s.t('ct_until', {'date': dateTime(context, DateTime.tryParse('${a['ends_at']}'), time: false)}),
                          s.t('ct_likes', {'n': '${a['likes'] ?? 0}'}),
                        ].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (a['status'] != 'archived')
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            key: Key('ct-ann-archive-${a['id']}'),
                            onPressed: () => _archive(a),
                            icon: const Icon(Icons.archive_outlined),
                            label: Text(s.t('ct_archive')),
                          ),
                        ),
                    ]),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementSheet extends StatefulWidget {
  const _AnnouncementSheet();
  @override
  State<_AnnouncementSheet> createState() => _AnnouncementSheetState();
}

class _AnnouncementSheetState extends State<_AnnouncementSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _image = TextEditingController();
  final _path = TextEditingController();
  final _label = TextEditingController();
  bool _pinned = false;
  DateTime? _ends;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _body, _image, _path, _label]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('ct_new'), style: Theme.of(context).textTheme.titleMedium),
            TextField(key: const Key('ct-a-title'), controller: _title, maxLength: 120, decoration: InputDecoration(labelText: s.t('ct_aTitle'))),
            TextField(
              key: const Key('ct-a-body'),
              controller: _body,
              minLines: 3,
              maxLines: 6,
              maxLength: 500,
              decoration: InputDecoration(labelText: s.t('ct_aBody'), alignLabelWithHint: true),
            ),
            MediaUrlField(controller: _image, purpose: 'site', label: s.t('ct_aImage')),
            TextField(
              key: const Key('ct-a-path'),
              controller: _path,
              decoration: InputDecoration(labelText: s.t('ct_aPath'), helperText: s.t('ct_aPathHint')),
            ),
            TextField(key: const Key('ct-a-label'), controller: _label, maxLength: 40, decoration: InputDecoration(labelText: s.t('ct_aLabel'))),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _pinned,
              onChanged: (v) => setState(() => _pinned = v),
              title: Text(s.t('ct_aPinned')),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_busy),
              title: Text(_ends == null ? s.t('ct_aNoEnd') : s.t('ct_until', {'date': dateTime(context, _ends, time: false)})),
              trailing: TextButton(
                onPressed: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now.add(const Duration(days: 7)));
                  if (d != null) setState(() => _ends = DateTime(d.year, d.month, d.day, 23, 59));
                },
                child: Text(s.t('ct_aPickEnd')),
              ),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('ct-a-save'),
              onPressed: () {
                final path = _path.text.trim();
                final label = _label.text.trim();
                final img = _image.text.trim();
                if (_title.text.trim().length < 3 || _body.text.trim().isEmpty) return setState(() => _error = s.t('ct_aRule'));
                if (path.isEmpty != label.isEmpty) return setState(() => _error = s.t('ct_aLinkRule'));
                if (path.isNotEmpty && !RegExp(r'^/(?!/)[A-Za-z0-9/_.?=&%-]*$').hasMatch(path)) {
                  return setState(() => _error = s.t('ct_aPathRule'));
                }
                Navigator.pop(context, {
                  'title': _title.text.trim(),
                  'body': _body.text.trim(),
                  if (img.isNotEmpty) 'image_url': img,
                  if (path.isNotEmpty) 'link_path': path,
                  if (label.isNotEmpty) 'link_label': label,
                  'pinned': _pinned,
                  if (_ends != null) 'ends_at': _ends!.toUtc().toIso8601String(),
                });
              },
              child: Text(s.t('ct_publish')),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pages du site ───────────────────────────────────────────────────────────────────────────

const _homeFields = [
  ('badge', 80, false), ('titre', 120, false), ('sous_titre', 320, true), ('image_url', 1500, false),
  ('image_alt', 160, false), ('video_url', 1500, false), ('appel_titre', 120, false), ('appel_texte', 400, true),
];
const _aboutFields = [
  ('titre', 120, false), ('introduction', 600, true), ('image_url', 1500, false), ('image_alt', 160, false),
  ('video_url', 1500, false), ('mission', 600, true), ('vision', 600, true), ('histoire', 6000, true),
];
const _founderFields = [('nom', 120, false), ('role', 120, false), ('texte', 1200, true), ('photo_url', 1500, false)];

class _SitePage extends StatefulWidget {
  const _SitePage({required this.slug});
  final String slug;
  @override
  State<_SitePage> createState() => _SitePageState();
}

class _SitePageState extends State<_SitePage> {
  final _c = <String, TextEditingController>{};
  final _founder = <String, TextEditingController>{};
  final _year = TextEditingController();
  List<List<TextEditingController>> _values = [];
  List<List<TextEditingController>> _gallery = [];
  List<List<TextEditingController>> _docs = [];
  bool _published = false;
  bool _loaded = false;
  bool _busy = false;
  Object? _error;
  bool _started = false;

  bool get _about => widget.slug == 'a_propos';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    for (final c in [..._c.values, ..._founder.values, _year, for (final r in [..._values, ..._gallery, ..._docs]) ...r]) {
      c.dispose();
    }
    super.dispose();
  }

  List<TextEditingController> _row(List<String> v) => [for (final x in v) TextEditingController(text: x)];

  Future<void> _load() async {
    try {
      final rows = jsonList(await AppScope.of(context).api.fn('siteContentAdmin'));
      final row = rows.where((r) => r['slug'] == widget.slug).firstOrNull ?? const {};
      final content = jsonMap(row['content']);
      if (!mounted) return;
      setState(() {
        for (final f in _about ? _aboutFields : _homeFields) {
          _c[f.$1] = TextEditingController(text: '${content[f.$1] ?? ''}');
        }
        if (_about) {
          final fo = jsonMap(content['fondateur']);
          for (final f in _founderFields) {
            _founder[f.$1] = TextEditingController(text: '${fo[f.$1] ?? ''}');
          }
          _year.text = content['annee_creation'] == null ? '' : '${content['annee_creation']}';
          _values = [for (final v in jsonList(content['valeurs'])) _row(['${v['titre'] ?? ''}', '${v['texte'] ?? ''}'])];
          _gallery = [for (final v in jsonList(content['galerie'])) _row(['${v['url'] ?? ''}', '${v['alt'] ?? ''}'])];
          _docs = [for (final v in jsonList(content['documents'])) _row(['${v['titre'] ?? ''}', '${v['url'] ?? ''}', '${v['taille'] ?? ''}'])];
        }
        _published = row['is_published'] == true;
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Map<String, dynamic> _content() => {
    for (final f in _about ? _aboutFields : _homeFields) f.$1: _c[f.$1]!.text.trim(),
    if (_about) ...{
      'fondateur': {for (final f in _founderFields) f.$1: _founder[f.$1]!.text.trim()},
      'annee_creation': int.tryParse(_year.text.trim()),
      'valeurs': [
        for (final r in _values)
          if (r[0].text.trim().isNotEmpty) {'titre': r[0].text.trim(), 'texte': r[1].text.trim()},
      ],
      'galerie': [
        for (final r in _gallery)
          if (r[0].text.trim().isNotEmpty) {'url': r[0].text.trim(), 'alt': r[1].text.trim()},
      ],
      'documents': [
        for (final r in _docs)
          if (r[0].text.trim().isNotEmpty) {'titre': r[0].text.trim(), 'url': r[1].text.trim(), 'taille': r[2].text.trim()},
      ],
    },
  };

  Future<void> _save() async {
    final s = S.of(context);
    final c = _content();
    if ('${c['titre']}'.length < 3) return _snack(context, s.t('ct_titleRule'));
    for (final k in ['image_url', 'video_url']) {
      final u = '${c[k]}';
      if (u.isNotEmpty && !u.startsWith('https://')) return _snack(context, s.t('ct_httpsRule'));
    }
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('siteContentSave', {'slug': widget.slug, 'content': c, 'is_published': _published});
      if (mounted) _snack(context, s.t('ct_saved'));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(S s, (String, int, bool) f, Map<String, TextEditingController> m, String prefix) {
    final key = f.$1;
    if (key.endsWith('_url')) {
      return MediaUrlField(controller: m[key]!, purpose: 'site', label: s.t('ct_f_$key'), maxLength: f.$2);
    }
    return TextField(
      key: Key('$prefix-$key'),
      controller: m[key],
      maxLength: f.$2,
      minLines: f.$3 ? 2 : 1,
      maxLines: f.$3 ? 8 : 1,
      decoration: InputDecoration(labelText: s.t('ct_f_$key')),
    );
  }

  Widget _rows(S s, String title, List<List<TextEditingController>> rows, List<String> labels, int max, VoidCallback onAdd) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(title),
      for (var i = 0; i < rows.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(children: [
                  for (var j = 0; j < labels.length; j++)
                    labels[j] == 'ct_f_url'
                        ? MediaUrlField(controller: rows[i][j], purpose: 'site', label: s.t(labels[j]))
                        : TextField(controller: rows[i][j], decoration: InputDecoration(labelText: s.t(labels[j]))),
                ]),
              ),
              IconButton(
                tooltip: s.t('sp_remove'),
                onPressed: () => setState(() => rows.removeAt(i)),
                icon: const Icon(Icons.close),
              ),
            ]),
          ),
        ),
      if (rows.length < max)
        TextButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(s.t('ct_add'))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.t(_about ? 'ct_aboutIntro' : 'ct_homeIntro')),
            SwitchListTile(
              key: Key('ct-pub-${widget.slug}'),
              contentPadding: EdgeInsets.zero,
              value: _published,
              onChanged: (v) => setState(() => _published = v),
              title: Text(s.t('ct_publishedSwitch')),
              subtitle: Text(s.t('ct_publishedHint')),
            ),
            for (final f in _about ? _aboutFields : _homeFields) _field(s, f, _c, 'ct-${widget.slug}'),
            if (_about) ...[
              TextField(
                key: const Key('ct-year'),
                controller: _year,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.t('ct_f_annee_creation')),
              ),
              SectionTitle(s.t('ct_founder')),
              for (final f in _founderFields) _field(s, f, _founder, 'ct-founder'),
              _rows(s, s.t('ct_values'), _values, const ['ct_f_vtitre', 'ct_f_vtexte'], 6,
                  () => setState(() => _values.add(_row(['', ''])))),
              _rows(s, s.t('ct_gallery'), _gallery, const ['ct_f_url', 'ct_f_alt'], 12,
                  () => setState(() => _gallery.add(_row(['', ''])))),
              _rows(s, s.t('ct_docs'), _docs, const ['ct_f_dtitre', 'ct_f_url', 'ct_f_taille'], 6,
                  () => setState(() => _docs.add(_row(['', '', ''])))),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              key: Key('ct-save-${widget.slug}'),
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
