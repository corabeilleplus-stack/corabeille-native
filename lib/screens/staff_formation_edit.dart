// Fiche et sessions d'une formation dans l'application (propriétaire, 10/12/2026 : « tout doit
// être natif »). Administration et responsable académique (vérifié par le serveur).
// - Fiche : formationStaffGet (tous les champs modifiables, brouillon compris), formationSave.
//   Les champs non affichés ici (options de paiement, questions, matériel…) sont renvoyés tels
//   qu'ils étaient : rien n'est écrasé par une valeur par défaut.
// - Sessions : formationSaveSessions reçoit TOUTES les sessions (une session absente serait
//   annulée par le serveur) ; on modifie donc la liste complète puis on l'envoie.
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

const kFormationModes = ['online_self', 'online_live', 'classroom', 'field', 'private'];
const kSessionModes = ['online_live', 'classroom', 'field', 'private'];
const kFormationLevels = ['beginner', 'intermediate', 'advanced'];

class FormationEditor extends StatefulWidget {
  const FormationEditor({super.key, this.id});
  final String? id;
  @override
  State<FormationEditor> createState() => _FormationEditorState();
}

class _FormationEditorState extends State<FormationEditor> {
  Map<String, dynamic> _row = {};
  bool _loading = true;
  Object? _error;
  bool _busy = false;
  bool _started = false;
  final _title = TextEditingController();
  final _short = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController(text: '0');
  final _hours = TextEditingController();
  final _instructor = TextEditingController();
  final _bio = TextEditingController();
  final _theme = TextEditingController();
  final _image = TextEditingController();
  bool _free = false;
  bool _published = false;
  bool _featured = false;
  bool _onRequest = false;
  bool _private = false;
  String? _level;
  Set<String> _modes = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.id == null) {
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _short, _desc, _price, _hours, _instructor, _bio, _theme, _image]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('formationStaffGet', {'id': widget.id}));
      if (!mounted) return;
      String txt(String k) => '${r[k] ?? ''}';
      setState(() {
        _row = r;
        _title.text = txt('title');
        _short.text = txt('short_description');
        _desc.text = txt('description');
        _price.text = '${asInt(r['price'] ?? r['price_xof'])}';
        _hours.text = r['duration_hours'] == null ? '' : '${r['duration_hours']}';
        _instructor.text = txt('instructor_name');
        _bio.text = txt('instructor_bio');
        _theme.text = txt('theme');
        _image.text = txt('image_url');
        _free = r['is_free'] == true;
        _published = r['is_published'] == true;
        _featured = r['is_featured'] == true;
        _onRequest = r['on_request'] == true;
        _private = r['visibility'] == 'private';
        _level = kFormationLevels.contains(r['level']) ? '${r['level']}' : null;
        _modes = {for (final m in (r['modes'] as List? ?? const [])) '$m'};
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    // Base : la fiche telle qu'elle est (champs non affichés compris), sans les valeurs vides.
    final values = <String, dynamic>{
      for (final e in _row.entries)
        if (e.key != 'id' && e.key != 'updated_at' && e.value != null) e.key: e.value,
      'title': _title.text.trim(),
      'short_description': _short.text.trim(),
      'description': _desc.text,
      'price': _free ? 0 : (int.tryParse(_price.text.trim()) ?? 0),
      'is_free': _free,
      if (_level != null) 'level': _level,
      'duration_hours': double.tryParse(_hours.text.replaceAll(',', '.').trim()),
      'instructor_name': _instructor.text.trim(),
      'instructor_bio': _bio.text.trim(),
      'theme': _theme.text.trim(),
      'image_url': _image.text.trim(),
      'is_published': _published,
      'is_featured': _featured,
      'on_request': _onRequest,
      'visibility': _private ? 'private' : 'public',
      'modes': [for (final m in kFormationModes) if (_modes.contains(m)) m],
    };
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('formationSave', {'id': ?widget.id, 'values': values});
      if (mounted) Haptics.success(context);
      messenger.showSnackBar(SnackBar(content: Text(s.t('set_saved'))));
      nav.pop(true);
    } catch (e) {
      if (mounted) {
        Haptics.error(context);
        messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.id == null ? s.t('fe_new') : s.t('fe_edit'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorState(_error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                TextField(
                  key: const Key('fe-title'),
                  controller: _title,
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.t('fe_title')),
                ),
                TextField(
                  controller: _short,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: s.t('fe_short')),
                ),
                TextField(
                  controller: _desc,
                  minLines: 4,
                  maxLines: 16,
                  maxLength: 20000,
                  decoration: InputDecoration(labelText: s.t('fe_desc'), alignLabelWithHint: true),
                ),
                SectionTitle(s.t('fe_price')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _free,
                  title: Text(s.t('fe_free')),
                  onChanged: (v) => setState(() => _free = v),
                ),
                if (!_free)
                  TextField(
                    key: const Key('fe-price'),
                    controller: _price,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: s.t('fe_priceXof'), suffixText: 'F CFA'),
                  ),
                SectionTitle(s.t('fe_how')),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final m in kFormationModes)
                      FilterChip(
                        key: Key('fe-mode-$m'),
                        label: Text(s.t('fe_mode_$m')),
                        selected: _modes.contains(m),
                        onSelected: (v) => setState(() => v ? _modes.add(m) : _modes.remove(m)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _level,
                  decoration: InputDecoration(labelText: s.t('fe_level')),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(s.t('fe_levelNone'))),
                    for (final l in kFormationLevels) DropdownMenuItem<String?>(value: l, child: Text(s.t('fe_level_$l'))),
                  ],
                  onChanged: (v) => setState(() => _level = v),
                ),
                TextField(
                  controller: _hours,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: s.t('fe_hours')),
                ),
                TextField(controller: _theme, maxLength: 80, decoration: InputDecoration(labelText: s.t('fe_theme'))),
                SectionTitle(s.t('fe_trainer')),
                TextField(controller: _instructor, maxLength: 200, decoration: InputDecoration(labelText: s.t('fe_trainerName'))),
                TextField(controller: _bio, maxLines: 3, maxLength: 5000, decoration: InputDecoration(labelText: s.t('fe_trainerBio'))),
                TextField(
                  controller: _image,
                  keyboardType: TextInputType.url,
                  maxLength: 2000,
                  decoration: InputDecoration(labelText: s.t('fe_image')),
                ),
                SectionTitle(s.t('fe_visibility')),
                SwitchListTile(
                  key: const Key('fe-published'),
                  contentPadding: EdgeInsets.zero,
                  value: _published,
                  title: Text(s.t('fe_published')),
                  onChanged: (v) => setState(() => _published = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _featured,
                  title: Text(s.t('fe_featured')),
                  onChanged: (v) => setState(() => _featured = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _private,
                  title: Text(s.t('fe_private')),
                  subtitle: Text(s.t('fe_privateHelp')),
                  onChanged: (v) => setState(() => _private = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _onRequest,
                  title: Text(s.t('fe_onRequest')),
                  onChanged: (v) => setState(() => _onRequest = v),
                ),
                if (widget.id != null) TaxGroupField(kind: 'formation', id: widget.id!),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('fe-save'),
                  onPressed: _busy || _title.text.trim().length < 2 ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(s.t('save')),
                ),
              ],
            ),
    );
  }
}

/// Sessions d'une formation : liste complète, modifiée ici puis envoyée en une fois.
class SessionsEditor extends StatefulWidget {
  const SessionsEditor({super.key, required this.formationId, required this.sessions});
  final String formationId;
  final List<Map<String, dynamic>> sessions;
  @override
  State<SessionsEditor> createState() => _SessionsEditorState();
}

class _SessionsEditorState extends State<SessionsEditor> {
  late final List<Map<String, dynamic>> _list = [
    for (final x in widget.sessions)
      {
        'id': x['id'],
        'title': x['title'],
        'mode': kSessionModes.contains(x['mode']) ? x['mode'] : 'classroom',
        'starts_at': x['starts_at'],
        'ends_at': x['ends_at'],
        'location': x['location'],
        'meeting_url': x['meeting_url'],
        'capacity': x['capacity'],
        'status': x['status'] ?? 'scheduled',
      },
  ];
  bool _busy = false;
  bool _dirty = false;

  Future<void> _edit(int? i) async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SessionSheet(session: i == null ? null : _list[i]),
    );
    if (v == null) return;
    setState(() {
      if (i == null) {
        _list.add(v);
      } else {
        _list[i] = {..._list[i], ...v};
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('formationSaveSessions', {
        'formation_id': widget.formationId,
        'sessions': [
          for (final x in _list)
            {
              for (final e in x.entries)
                if (e.value != null && !(e.key == 'title' && '${e.value}'.trim().isEmpty)) e.key: e.value,
            },
        ],
      });
      if (mounted) Haptics.success(context);
      messenger.showSnackBar(SnackBar(content: Text(s.t('set_saved'))));
      nav.pop(true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('frm_sessions'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('se-add'),
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: Text(s.t('se_add')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Text(s.t('se_help'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (_list.isEmpty)
            EmptyState(s.t('frm_noSessions'), icon: Icons.event)
          else
            ListGroup(
              children: [
                for (var i = 0; i < _list.length; i++)
                  CompactTile(
                    key: Key('se-$i'),
                    icon: _list[i]['status'] == 'cancelled' ? Icons.event_busy : Icons.event,
                    title: '${(_list[i]['title'] ?? '').toString().isEmpty ? s.t('frm_mode_${_list[i]['mode']}') : _list[i]['title']}',
                    subtitle: [
                      dateTime(context, DateTime.tryParse('${_list[i]['starts_at'] ?? ''}')),
                      s.t('se_st_${_list[i]['status']}'),
                    ].join(', '),
                    onTap: () => _edit(i),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('se-save'),
            onPressed: _busy || !_dirty ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(s.t('save')),
          ),
        ],
      ),
    );
  }
}

class _SessionSheet extends StatefulWidget {
  const _SessionSheet({this.session});
  final Map<String, dynamic>? session;
  @override
  State<_SessionSheet> createState() => _SessionSheetState();
}

class _SessionSheetState extends State<_SessionSheet> {
  late final _title = TextEditingController(text: '${widget.session?['title'] ?? ''}');
  late final _place = TextEditingController(text: '${widget.session?['location'] ?? ''}');
  late final _url = TextEditingController(text: '${widget.session?['meeting_url'] ?? ''}');
  late final _cap = TextEditingController(text: '${widget.session?['capacity'] ?? ''}');
  late String _mode = '${widget.session?['mode'] ?? 'classroom'}';
  late String _status = '${widget.session?['status'] ?? 'scheduled'}';
  late DateTime? _start = DateTime.tryParse('${widget.session?['starts_at'] ?? ''}')?.toLocal();
  late DateTime? _end = DateTime.tryParse('${widget.session?['ends_at'] ?? ''}')?.toLocal();

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _url.dispose();
    _cap.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1500)),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial ?? DateTime(d.year, d.month, d.day, 9)));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final urlOk = _url.text.trim().isEmpty || Uri.tryParse(_url.text.trim())?.hasScheme == true;
    final ok = _start != null && urlOk && (_end == null || _end!.isAfter(_start!));
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: _title, maxLength: 120, decoration: InputDecoration(labelText: s.t('se_title'))),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _mode,
              decoration: InputDecoration(labelText: s.t('fe_how')),
              items: [for (final m in kSessionModes) DropdownMenuItem(value: m, child: Text(s.t('frm_mode_$m')))],
              onChanged: (v) => setState(() => _mode = v ?? _mode),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('se-start'),
                    onPressed: () async {
                      final d = await _pick(_start);
                      if (d != null) setState(() => _start = d);
                    },
                    child: Text(_start == null ? s.t('se_start') : dateTime(context, _start)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final d = await _pick(_end ?? _start);
                      if (d != null) setState(() => _end = d);
                    },
                    child: Text(_end == null ? s.t('se_end') : dateTime(context, _end)),
                  ),
                ),
              ],
            ),
            TextField(controller: _place, maxLength: 200, decoration: InputDecoration(labelText: s.t('se_place'))),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('se_url'), errorText: urlOk ? null : s.t('se_urlBad')),
            ),
            TextField(
              controller: _cap,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('se_capacity')),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                for (final st in const ['scheduled', 'done', 'cancelled'])
                  ButtonSegment(value: st, label: Text(s.t('se_st_$st'))),
              ],
              selected: {_status},
              onSelectionChanged: (v) => setState(() => _status = v.first),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('se-ok'),
              onPressed: !ok
                  ? null
                  : () => Navigator.pop(context, {
                      'title': _title.text.trim(),
                      'mode': _mode,
                      'starts_at': _start!.toUtc().toIso8601String(),
                      'ends_at': _end?.toUtc().toIso8601String() ?? '',
                      'location': _place.text.trim(),
                      'meeting_url': _url.text.trim(),
                      'capacity': int.tryParse(_cap.text.trim()),
                      'status': _status,
                    }),
              child: Text(s.t('confirm')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Groupe de taxe e-MECeF d'une formation, d'un formulaire ou d'un article prêté (emcfTaxGroup,
/// emcfTaxGroupSave). Visible si le serveur le permet ; modifiable par l'administration seule.
class TaxGroupField extends StatefulWidget {
  const TaxGroupField({super.key, required this.kind, required this.id});
  final String kind;
  final String id;
  @override
  State<TaxGroupField> createState() => _TaxGroupFieldState();
}

class _TaxGroupFieldState extends State<TaxGroupField> {
  Map<String, dynamic>? _d;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AppScope.of(context).api.fn('emcfTaxGroup', {'kind': widget.kind, 'id': widget.id}).then((r) {
      if (mounted) setState(() => _d = jsonMap(r));
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final group = d['group'] as String?;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DropdownButtonFormField<String?>(
        isExpanded: true,
        key: const Key('tax-group'),
        initialValue: group,
        decoration: InputDecoration(labelText: s.t('tax_group'), helperText: s.t('tax_groupHelp')),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(s.t('tax_none'))),
          for (final g in const ['A', 'B', 'C', 'D', 'E', 'F']) DropdownMenuItem<String?>(value: g, child: Text(s.t('tax_$g'))),
        ],
        onChanged: d['can_edit'] != true
            ? null
            : (v) async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await AppScope.of(context).api.fn('emcfTaxGroupSave', {'kind': widget.kind, 'id': widget.id, 'group': v});
                  setState(() => _d = {...d, 'group': v});
                  messenger.showSnackBar(SnackBar(content: Text(s.t('set_saved'))));
                } catch (e) {
                  if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
                }
              },
      ),
    );
  }
}
