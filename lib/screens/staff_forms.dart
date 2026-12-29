// Formulaires et enquêtes (parité du 28/12/2026) : même module que le site (/admin/formulaires) :
// liste (surveyFormsStaff), publication, lien public, constructeur (questions, choix, conditions),
// réponses (surveyResponsesStaff) avec répartition des choix et export CSV. Administration,
// marketing et responsable académique ; écritures par businessCommand (rôles vérifiés par le serveur).
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/qr_view.dart';

const kFormRoles = {'admin', 'marketing_manager', 'academic_manager'};
const kQuestionTypes = ['text', 'textarea', 'single_choice', 'multiple_choice', 'rating', 'file', 'geolocation', 'date', 'email', 'phone', 'number'];
const _choiceTypes = ['single_choice', 'multiple_choice', 'rating'];
const _categories = ['survey', 'feedback', 'field_data', 'registration', 'quiz', 'other'];

String _genId() {
  final r = Random.secure();
  const a = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return 'q_${List.generate(8, (_) => a[r.nextInt(a.length)]).join()}';
}

String publicFormUrl(String id) => 'https://corabeille.com/formulaire/$id';

void _snack(BuildContext context, String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

class StaffFormsScreen extends StatefulWidget {
  const StaffFormsScreen({super.key});
  @override
  State<StaffFormsScreen> createState() => _StaffFormsScreenState();
}

class _StaffFormsScreenState extends State<StaffFormsScreen> {
  List<Map<String, dynamic>>? _items;
  Object? _error;
  String? _busy;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('surveyFormsStaff', {}));
      if (mounted) setState(() => (_items = jsonList(r['items']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _command(Map<String, dynamic> body, String done) async {
    final s = S.of(context);
    setState(() => _busy = '${body['id'] ?? 'new'}');
    try {
      await AppScope.of(context).api.fn('businessCommand', {'entity': 'SurveyForm', ...body});
      if (!mounted) return;
      _snack(context, s.t(done));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _edit([Map<String, dynamic>? f]) async {
    final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => FormBuilderScreen(form: f)));
    if (v == null) return;
    await _command({'action': f == null ? 'create' : 'update', if (f != null) 'id': f['id'], 'values': v}, f == null ? 'sf_created' : 'sf_updated');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
          Text(s.t('sf_intro'), style: Theme.of(context).textTheme.bodySmall),
          if (items.isEmpty) EmptyState(s.t('sf_none')),
          for (final f in items)
            Card(
              key: Key('sf-${f['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text('${f['title']}', style: Theme.of(context).textTheme.titleMedium)),
                    Chip(label: Text(s.t(f['is_published'] == true ? 'sf_published' : 'sf_draft'))),
                  ]),
                  Text([
                    s.has('sf_cat_${f['category']}') ? s.t('sf_cat_${f['category']}') : '${f['category'] ?? ''}',
                    s.t('sf_questions', {'n': '${(f['questions'] as List?)?.length ?? 0}'}),
                    if (f['is_anonymous'] == true) s.t('sf_anonymous'),
                  ].where((x) => x.isNotEmpty).join(' · '), style: Theme.of(context).textTheme.bodySmall),
                  Wrap(spacing: 2, children: [
                    TextButton.icon(key: Key('sf-resp-${f['id']}'), icon: const Icon(Icons.bar_chart), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FormResponsesScreen(form: f))), label: Text(s.t('sf_responses'))),
                    TextButton.icon(key: Key('sf-edit-${f['id']}'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(f), label: Text(s.t('fw_edit'))),
                    TextButton.icon(
                      key: Key('sf-pub-${f['id']}'),
                      icon: Icon(f['is_published'] == true ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: _busy != null
                          ? null
                          : () {
                              final qs = (f['questions'] as List?) ?? const [];
                              if (f['is_published'] != true && ('${f['title'] ?? ''}'.trim().isEmpty || qs.isEmpty)) return _snack(context, s.t('sf_incomplete'));
                              _command({'action': 'update', 'id': f['id'], 'values': {'is_published': f['is_published'] != true}}, f['is_published'] == true ? 'sf_hidden' : 'sf_publishedDone');
                            },
                      label: Text(s.t(f['is_published'] == true ? 'sf_hide' : 'sf_publish')),
                    ),
                    TextButton.icon(
                      key: Key('sf-link-${f['id']}'),
                      icon: const Icon(Icons.link),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('${f['title']}'),
                          content: Column(mainAxisSize: MainAxisSize.min, children: [
                            QrView(publicFormUrl('${f['id']}'), size: 200),
                            SelectableText(publicFormUrl('${f['id']}')),
                            if (f['is_published'] != true) Text(s.t('sf_linkDraft'), style: Theme.of(c).textTheme.bodySmall),
                          ]),
                          actions: [
                            TextButton(
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: publicFormUrl('${f['id']}')));
                                if (c.mounted) Navigator.pop(c);
                                if (mounted) _snack(this.context, s.t('sf_linkCopied'));
                              },
                              child: Text(s.t('xc_copy')),
                            ),
                          ],
                        ),
                      ),
                      label: Text(s.t('sf_link')),
                    ),
                    TextButton.icon(
                      key: Key('sf-del-${f['id']}'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _busy != null
                          ? null
                          : () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  content: Text(s.t('sf_deleteConfirm', {'title': '${f['title']}'})),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('fw_back'))),
                                    FilledButton(key: const Key('sf-del-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('hs_ruleDelete'))),
                                  ],
                                ),
                              );
                              if (ok == true) await _command({'action': 'delete', 'id': f['id']}, 'sf_deleted');
                            },
                      label: Text(s.t('hs_ruleDelete')),
                    ),
                  ]),
                ]),
              ),
            ),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.t('sf_title'))),
      floatingActionButton: items == null ? null : FloatingActionButton.extended(key: const Key('sf-new'), onPressed: _edit, icon: const Icon(Icons.add), label: Text(s.t('sf_new'))),
      body: body,
    );
  }
}

/// Constructeur d'un formulaire : titre, objet, catégorie, options, questions (type, intitulé,
/// aide, obligatoire, choix, condition d'affichage). Nouveau formulaire : brouillon.
class FormBuilderScreen extends StatefulWidget {
  const FormBuilderScreen({super.key, this.form});
  final Map<String, dynamic>? form;
  @override
  State<FormBuilderScreen> createState() => _FormBuilderScreenState();
}

class _FormBuilderScreenState extends State<FormBuilderScreen> {
  late final _title = TextEditingController(text: '${widget.form?['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${widget.form?['description'] ?? ''}');
  late final _thanks = TextEditingController(text: '${widget.form?['thank_you_message'] ?? ''}');
  late String _category = _categories.contains(widget.form?['category']) ? '${widget.form!['category']}' : 'survey';
  late bool _published = widget.form?['is_published'] == true;
  late bool _anonymous = widget.form?['is_anonymous'] == true;
  late bool _multiple = widget.form?['allow_multiple_submissions'] == true;
  late final List<Map<String, dynamic>> _qs = [
    for (final q in jsonList(widget.form?['questions'])) {...q, 'options': [for (final o in (q['options'] as List? ?? const [])) '$o']},
  ];
  int _version = 0;

  @override
  void dispose() {
    for (final c in [_title, _desc, _thanks]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _problem(S s) {
    if (_title.text.trim().isEmpty) return s.t('sf_errTitle');
    if (_qs.isEmpty) return s.t('sf_errNoQuestion');
    if (_qs.any((q) => '${q['label'] ?? ''}'.trim().isEmpty)) return s.t('sf_errLabel');
    if (_qs.any((q) => ['single_choice', 'multiple_choice'].contains(q['type']) && !(q['options'] as List).any((o) => '$o'.trim().isNotEmpty))) return s.t('sf_errChoices');
    return null;
  }

  Map<String, dynamic> _values() => {
        'title': _title.text.trim(),
        'description': _desc.text.trim(),
        'category': _category,
        'is_published': _published,
        'is_anonymous': _anonymous,
        'allow_multiple_submissions': _multiple,
        'thank_you_message': _thanks.text.trim(),
        'questions': [
          for (final q in _qs)
            {
              'id': q['id'],
              'type': q['type'],
              'label': '${q['label']}'.trim(),
              if ('${q['description'] ?? ''}'.trim().isNotEmpty) 'description': '${q['description']}'.trim(),
              'required': q['required'] == true,
              'options': [for (final o in (q['options'] as List)) if ('$o'.trim().isNotEmpty) '$o'.trim()],
              if ('${q['condition_question_id'] ?? ''}'.isNotEmpty) ...{'condition_question_id': q['condition_question_id'], 'condition_value': '${q['condition_value'] ?? ''}'.trim()},
            },
        ],
      };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.form == null ? 'sf_new' : 'sf_editTitle'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        TextField(key: const Key('sf-f-title'), controller: _title, maxLength: 200, decoration: InputDecoration(labelText: s.t('sf_fTitle'), hintText: s.t('sf_fTitleHint'))),
        TextField(controller: _desc, maxLines: 3, maxLength: 5000, decoration: InputDecoration(labelText: s.t('sf_fDesc'))),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _category,
          decoration: InputDecoration(labelText: s.t('sf_fCategory')),
          items: [for (final c in _categories) DropdownMenuItem(value: c, child: Text(s.t('sf_cat_$c')))],
          onChanged: (v) => setState(() => _category = v ?? _category),
        ),
        TextField(controller: _thanks, maxLength: 2000, decoration: InputDecoration(labelText: s.t('sf_fThanks'), hintText: s.t('sf_fThanksHint'))),
        SwitchListTile(key: const Key('sf-f-pub'), contentPadding: EdgeInsets.zero, value: _published, onChanged: (v) => setState(() => _published = v), title: Text(s.t('sf_published'))),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _anonymous, onChanged: (v) => setState(() => _anonymous = v), title: Text(s.t('sf_fAnonymous'))),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _multiple, onChanged: (v) => setState(() => _multiple = v), title: Text(s.t('sf_fMultiple'))),
        const Divider(),
        if (_qs.isEmpty) Text(s.t('sf_noQuestion')),
        for (final (i, q) in _qs.indexed) _question(i, q),
        OutlinedButton.icon(
          key: const Key('sf-add-q'),
          icon: const Icon(Icons.add),
          onPressed: () => setState(() => _qs.add({'id': _genId(), 'type': 'text', 'label': '', 'required': false, 'options': <String>[]})),
          label: Text(s.t('sf_addQuestion')),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('sf-f-save'),
          onPressed: () {
            final p = _problem(s);
            if (p != null) return _snack(context, p);
            Navigator.pop(context, _values());
          },
          child: Text(s.t(widget.form == null ? 'sf_create' : 'cs_save')),
        ),
      ]),
    );
  }

  Widget _question(int i, Map<String, dynamic> q) {
    final s = S.of(context);
    final opts = q['options'] as List;
    final candidates = _qs.where((x) => x['id'] != q['id'] && _choiceTypes.contains(x['type'])).toList();
    return Card(
      key: Key('sf-q-$i-$_version'),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text('${i + 1}.', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: kQuestionTypes.contains(q['type']) ? '${q['type']}' : 'text',
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('sf_qType')),
                items: [for (final t in kQuestionTypes) DropdownMenuItem(value: t, child: Text(s.t('sf_t_$t')))],
                onChanged: (v) => setState(() => q['type'] = v),
              ),
            ),
            IconButton(
              tooltip: s.t('sf_up'),
              icon: const Icon(Icons.arrow_upward),
              onPressed: i == 0
                  ? null
                  : () => setState(() {
                        _qs.insert(i - 1, _qs.removeAt(i));
                        _version++;
                      }),
            ),
            IconButton(
              tooltip: s.t('sf_down'),
              icon: const Icon(Icons.arrow_downward),
              onPressed: i == _qs.length - 1
                  ? null
                  : () => setState(() {
                        _qs.insert(i + 1, _qs.removeAt(i));
                        _version++;
                      }),
            ),
            IconButton(tooltip: s.t('xc_remove'), icon: const Icon(Icons.delete_outline), onPressed: () => setState(() {
                _qs.removeAt(i);
                _version++;
              })),
          ]),
          TextFormField(key: Key('sf-q-label-$i'), initialValue: '${q['label'] ?? ''}', maxLength: 500, decoration: InputDecoration(labelText: s.t('sf_qLabel')), onChanged: (v) => q['label'] = v),
          TextFormField(initialValue: '${q['description'] ?? ''}', maxLength: 1000, decoration: InputDecoration(labelText: s.t('sf_qHelp')), onChanged: (v) => q['description'] = v),
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: q['required'] == true, title: Text(s.t('sf_qRequired')), onChanged: (v) => setState(() => q['required'] = v == true)),
          if (['single_choice', 'multiple_choice'].contains(q['type'])) ...[
            Text(s.t('sf_qOptions'), style: Theme.of(context).textTheme.labelLarge),
            for (var j = 0; j < opts.length; j++)
              Row(children: [
                Expanded(child: TextFormField(key: Key('sf-q-opt-$i-$j-$_version'), initialValue: '${opts[j]}', maxLength: 200, onChanged: (v) => opts[j] = v)),
                IconButton(icon: const Icon(Icons.close), tooltip: s.t('xc_remove'), onPressed: () => setState(() {
                  opts.removeAt(j);
                  _version++;
                })),
              ]),
            TextButton.icon(key: Key('sf-q-addopt-$i'), icon: const Icon(Icons.add), onPressed: () => setState(() => opts.add('')), label: Text(s.t('sf_qAddOption'))),
          ],
          if (candidates.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: candidates.any((c) => c['id'] == q['condition_question_id']) ? '${q['condition_question_id']}' : '',
              isExpanded: true,
              decoration: InputDecoration(labelText: s.t('sf_qCondition')),
              items: [
                DropdownMenuItem(value: '', child: Text(s.t('sf_qNoCondition'))),
                for (final c in candidates) DropdownMenuItem(value: '${c['id']}', child: Text('${c['label']}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => q['condition_question_id'] = v ?? ''),
            ),
            if ('${q['condition_question_id'] ?? ''}'.isNotEmpty)
              TextFormField(initialValue: '${q['condition_value'] ?? ''}', decoration: InputDecoration(labelText: s.t('sf_qConditionValue')), onChanged: (v) => q['condition_value'] = v),
          ],
        ]),
      ),
    );
  }
}

/// Réponses d'un formulaire : répartition des choix, réponses libres, export CSV.
class FormResponsesScreen extends StatefulWidget {
  const FormResponsesScreen({super.key, required this.form});
  final Map<String, dynamic> form;
  @override
  State<FormResponsesScreen> createState() => _FormResponsesScreenState();
}

class _FormResponsesScreenState extends State<FormResponsesScreen> {
  List<Map<String, dynamic>>? _rows;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('surveyResponsesStaff', {'form_id': widget.form['id']}));
      if (mounted) setState(() => (_rows = jsonList(r['items']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Map<String, dynamic>> get _questions => jsonList(widget.form['questions']);

  String? _answer(Map<String, dynamic> r, dynamic qid) {
    for (final a in jsonList(r['answers'])) {
      if (a['question_id'] == qid) return '${a['value'] ?? ''}';
    }
    return null;
  }

  String _csv(S s) {
    String cell(Object? v) {
      var t = '${v ?? ''}';
      if (RegExp(r'^[=+\-@\t\r]').hasMatch(t)) t = "'$t";
      return RegExp(r'[,;"\n\r]').hasMatch(t) ? '"${t.replaceAll('"', '""')}"' : t;
    }

    final head = ['Date', s.t('sf_respondent'), 'Email', ..._questions.map((q) => q['label'])];
    final rows = [
      for (final r in _rows ?? const <Map<String, dynamic>>[])
        [r['created_date'], '${r['respondent_name'] ?? ''}'.isEmpty ? s.t('sf_anonymousShort') : r['respondent_name'], r['respondent_email'] ?? '', ..._questions.map((q) => _answer(r, q['id']) ?? '')],
    ];
    return [head, ...rows].map((r) => r.map(cell).join(',')).join('\r\n');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = _rows;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (rows == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('sf_respCount', {'n': '${rows.length}'}), style: Theme.of(context).textTheme.titleMedium),
          if (rows.isEmpty) EmptyState(s.t('sf_noResponses')),
          if (rows.isNotEmpty)
            for (final q in _questions) _stat(q, rows),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text('${widget.form['title']}'), actions: [
        if (rows != null && rows.isNotEmpty)
          IconButton(
            key: const Key('sf-csv'),
            tooltip: s.t('sf_csv'),
            icon: const Icon(Icons.ios_share),
            onPressed: () {
              const name = 'reponses.csv';
              SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(utf8.encode('\uFEFF${_csv(s)}')), mimeType: 'text/csv', name: name)], fileNameOverrides: const [name]));
            },
          ),
      ]),
      body: body,
    );
  }

  Widget _stat(Map<String, dynamic> q, List<Map<String, dynamic>> rows) {
    final s = S.of(context);
    final answers = [for (final r in rows) _answer(r, q['id'])].whereType<String>().where((a) => a.isNotEmpty).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${q['label']}', style: Theme.of(context).textTheme.titleSmall),
          Text(s.t('sf_answered', {'n': '${answers.length}'}), style: Theme.of(context).textTheme.bodySmall),
          if (_choiceTypes.contains(q['type'])) ...() {
            final dist = <String, int>{};
            for (final a in answers) {
              for (final v in a.split('; ')) {
                dist[v] = (dist[v] ?? 0) + 1;
              }
            }
            final entries = dist.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
            return [
              for (final e in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    SizedBox(width: 120, child: Text(e.key, overflow: TextOverflow.ellipsis)),
                    Expanded(child: LinearProgressIndicator(value: answers.isEmpty ? 0 : e.value / answers.length, minHeight: 10, semanticsLabel: e.key, semanticsValue: '${e.value}')),
                    SizedBox(width: 72, child: Text(' ${e.value} (${answers.isEmpty ? 0 : (e.value * 100 / answers.length).round()} %)', textAlign: TextAlign.right)),
                  ]),
                ),
            ];
          }()
          else ...[
            for (final a in answers.take(10)) Text('• $a'),
            if (answers.length > 10) Text(s.t('sf_more', {'n': '${answers.length - 10}'}), style: Theme.of(context).textTheme.bodySmall),
          ],
        ]),
      ),
    );
  }
}
