// Articles du blog dans l'application (propriétaire, 10/12/2026 : « tout doit être natif »).
// Mêmes fonctions du serveur que /admin/blog : blogPostsList (brouillons, publiés, tous),
// blogPostSave (création ou modification, schéma strict, lien court calculé par le serveur),
// blogPostDelete (après confirmation). Administration et marketing seulement (vérifié par le
// serveur).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../core/json.dart';

const kArticleRoles = {'admin', 'marketing_manager'};
const kArticleViews = ['drafts', 'published', 'all'];
const kArticleCategories = ['colony_health', 'harvest_techniques', 'seasons', 'news', 'testimonials', 'tips'];

class ArticlesScreen extends StatefulWidget {
  const ArticlesScreen({super.key});
  @override
  State<ArticlesScreen> createState() => _ArticlesScreenState();
}

class _ArticlesScreenState extends State<ArticlesScreen> {
  String _view = 'drafts';
  final _items = <Map<String, dynamic>>[];
  int _page = 0;
  int _total = 0;
  bool _more = false;
  bool _loading = false;
  bool _started = false;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load(reset: true));
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final page = reset ? 0 : _page + 1;
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('blogPostsList', {'view': _view, 'page': page}));
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(jsonList(d['items']));
        _page = page;
        _total = (d['total'] as num?)?.toInt() ?? _items.length;
        _more = d['has_more'] == true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic>? a) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ArticleEditor(article: a)),
    );
    if (changed == true) unawaited(_load(reset: true));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ar_title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('ar-new'),
        onPressed: () => _open(null),
        icon: const Icon(Icons.edit_note),
        label: Text(s.t('ar_new')),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final v in kArticleViews)
                  ChoiceChip(
                    key: Key('ar-view-$v'),
                    label: Text(s.t('ar_view_$v')),
                    selected: _view == v,
                    onSelected: (_) {
                      setState(() => _view = v);
                      unawaited(_load(reset: true));
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null && _items.isEmpty)
              ErrorState(_error!, onRetry: () => _load(reset: true))
            else if (_loading && _items.isEmpty)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (_items.isEmpty)
              EmptyState(s.t('ar_empty'), icon: Icons.article_outlined)
            else ...[
              Text(s.t('ar_count', {'n': '$_total'}), style: t.bodySmall),
              const SizedBox(height: 6),
              ListGroup(
                children: [
                  for (final a in _items)
                    CompactTile(
                      key: Key('ar-${a['id']}'),
                      icon: a['is_published'] == true ? Icons.public : Icons.edit_note,
                      title: '${a['title'] ?? ''}',
                      subtitle: [
                        s.t(a['is_published'] == true ? 'ar_published' : 'ar_draft'),
                        s.t('ar_cat_${a['category']}'),
                        dateTime(context, DateTime.tryParse('${a['updated_date'] ?? a['created_date'] ?? ''}'), time: false),
                      ].where((x) => x.isNotEmpty).join(', '),
                      onTap: () => _open(a),
                    ),
                ],
              ),
              if (_more)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton(onPressed: _loading ? null : () => _load(), child: Text(s.t('loadMore'))),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class ArticleEditor extends StatefulWidget {
  const ArticleEditor({super.key, this.article});
  final Map<String, dynamic>? article;
  @override
  State<ArticleEditor> createState() => _ArticleEditorState();
}

class _ArticleEditorState extends State<ArticleEditor> {
  late final Map<String, dynamic> _a = widget.article ?? const {};
  late final _title = TextEditingController(text: '${_a['title'] ?? ''}');
  late final _excerpt = TextEditingController(text: '${_a['excerpt'] ?? ''}');
  late final _content = TextEditingController(text: '${_a['content'] ?? ''}');
  late final _author = TextEditingController(text: '${_a['author_name'] ?? ''}');
  late final _cover = TextEditingController(text: '${_a['cover_image'] ?? ''}');
  late final _tags = TextEditingController(
    text: [for (final x in (_a['tags'] as List? ?? const [])) '$x'].join(', '),
  );
  late String _category = kArticleCategories.contains(_a['category']) ? '${_a['category']}' : 'news';
  late bool _published = _a['is_published'] == true;
  late String? _id = _a['id'] == null ? null : '${_a['id']}';
  bool _busy = false;
  bool _changed = false;

  @override
  void dispose() {
    for (final c in [_title, _excerpt, _content, _author, _cover, _tags]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final tags = _tags.text.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).take(20).toList();
      final row = jsonMap(
        await AppScope.of(context).api.fn('blogPostSave', {
          'id': ?_id,
          'values': {
            'title': _title.text.trim(),
            'excerpt': _excerpt.text.trim(),
            'content': _content.text,
            'cover_image': _cover.text.trim(),
            'category': _category,
            'author_name': _author.text.trim(),
            'tags': tags,
            'is_published': _published,
          },
        }),
      );
      _id ??= row['id'] == null ? null : '${row['id']}';
      _changed = true;
      if (mounted) Haptics.success(context);
      messenger.showSnackBar(SnackBar(content: Text(s.t(_published ? 'ar_savedPublished' : 'ar_savedDraft'))));
    } catch (e) {
      if (mounted) {
        Haptics.error(context);
        messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('ar_deleteTitle')),
        content: Text(s.t('ar_deleteText', {'title': _title.text})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('ar-delete-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('ar_delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('blogPostDelete', {'id': _id});
      messenger.showSnackBar(SnackBar(content: Text(s.t('ar_deleted'))));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_id == null ? s.t('ar_new') : s.t('ar_edit')),
          actions: [
            if (_id != null)
              IconButton(
                key: const Key('ar-delete'),
                tooltip: s.t('ar_delete'),
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            TextField(
              key: const Key('ar-title'),
              controller: _title,
              maxLength: 300,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('ar_fTitle')),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('ar-category'),
              initialValue: _category,
              decoration: InputDecoration(labelText: s.t('ar_fCategory')),
              items: [
                for (final c in kArticleCategories) DropdownMenuItem(value: c, child: Text(s.t('ar_cat_$c'))),
              ],
              onChanged: (v) => setState(() => _category = v ?? 'news'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _excerpt,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: s.t('ar_fExcerpt')),
            ),
            TextField(
              key: const Key('ar-content'),
              controller: _content,
              minLines: 8,
              maxLines: 30,
              decoration: InputDecoration(labelText: s.t('ar_fContent'), alignLabelWithHint: true),
            ),
            const SizedBox(height: 12),
            TextField(controller: _author, maxLength: 200, decoration: InputDecoration(labelText: s.t('ar_fAuthor'))),
            TextField(controller: _tags, decoration: InputDecoration(labelText: s.t('ar_fTags'))),
            const SizedBox(height: 12),
            TextField(
              controller: _cover,
              keyboardType: TextInputType.url,
              maxLength: 4000,
              decoration: InputDecoration(labelText: s.t('ar_fCover')),
            ),
            SwitchListTile(
              key: const Key('ar-published'),
              contentPadding: EdgeInsets.zero,
              value: _published,
              title: Text(s.t('ar_fPublished')),
              subtitle: Text(s.t('ar_fPublishedHelp')),
              onChanged: (v) => setState(() => _published = v),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('ar-save'),
              onPressed: _busy || _title.text.trim().length < 3 ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
