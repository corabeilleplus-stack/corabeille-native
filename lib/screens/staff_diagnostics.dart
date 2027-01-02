// Diagnostics des ruchers dans l'application (propriétaire, 10/12/2026 : « tout doit être
// natif », plus aucun renvoi vers /admin/diagnostics). Mêmes fonctions du serveur que le site :
// diagnosticsList (à traiter, les miens, libres, tous), diagnosticTechnicians, diagnosticAssign
// (l'administration confie ; un technicien prend une demande libre ou libère la sienne),
// updateDiagnostic (statut, rapport, recommandations ; « rapport envoyé » prévient la personne),
// diagnosticPhotoUrl (lien signé de 10 minutes). Le serveur vérifie chaque droit.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/identity.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../core/json.dart';
import '../ui/sectioned_list.dart';
import '../theme.dart';

const kDiagnosticRoles = {'admin', 'field_technician'};
const kDiagScopes = ['a_traiter', 'mine', 'unassigned', 'all'];
const kDiagStatuses = ['received', 'analyzing', 'report_sent', 'closed'];

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});
  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  String _scope = 'a_traiter';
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
      final d = jsonMap(await AppScope.of(context).api.fn('diagnosticsList', {'scope': _scope, 'page': page}));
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

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('dg_title'))),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final sc in kDiagScopes)
                  ChoiceChip(
                    key: Key('dg-scope-$sc'),
                    label: Text(s.t('dg_scope_$sc')),
                    selected: _scope == sc,
                    onSelected: (_) {
                      setState(() => _scope = sc);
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
              EmptyState(s.t('dg_empty'), icon: Icons.biotech_outlined)
            else ...[
              Text(s.t('dg_count', {'n': '$_total'}), style: t.bodySmall),
              const SizedBox(height: 6),
              ListGroup(
                children: [
                  for (final d in _items)
                    CompactTile(
                      key: Key('dg-${d['id']}'),
                      icon: Icons.hive_outlined,
                      title: '${d['requester_name'] ?? d['requester_email'] ?? s.t('dg_someone')}',
                      subtitle: [
                        s.t('dg_st_${d['status']}'),
                        if ((d['apiary_location'] ?? '').toString().isNotEmpty) '${d['apiary_location']}',
                        if (d['assignee_name'] != null) s.t('dg_by', {'name': '${d['assignee_name']}'}),
                      ].join(', '),
                      onTap: () async {
                        final changed = await context.push<bool>('/equipe/diagnostics/${d['id']}', extra: d);
                        if (changed == true) unawaited(_load(reset: true));
                      },
                    ),
                ],
              ),
              if (_more)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton(
                    onPressed: _loading ? null : () => _load(),
                    child: Text(s.t('loadMore')),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class DiagnosticDetailScreen extends StatefulWidget {
  const DiagnosticDetailScreen({super.key, required this.id, this.initial});
  final String id;
  final Map<String, dynamic>? initial;
  @override
  State<DiagnosticDetailScreen> createState() => _DiagnosticDetailScreenState();
}

class _DiagnosticDetailScreenState extends State<DiagnosticDetailScreen> {
  Map<String, dynamic>? _d;
  bool _isAdmin = false;
  String? _me;
  Object? _error;
  bool _busy = false;
  bool _changed = false;
  bool _started = false;
  List<Map<String, dynamic>> _techs = const [];
  final _photos = <String, String>{};
  final _report = TextEditingController();
  final _reco = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  @override
  void dispose() {
    _report.dispose();
    _reco.dispose();
    super.dispose();
  }

  /// Relit la demande depuis la liste du serveur (pas de lecture directe d'une demande).
  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      Map<String, dynamic>? found;
      var page = 0;
      var meta = <String, dynamic>{};
      while (found == null && page < 40) {
        meta = jsonMap(await api.fn('diagnosticsList', {'scope': 'all', 'page': page}));
        for (final x in jsonList(meta['items'])) {
          if ('${x['id']}' == widget.id) found = x;
        }
        if (meta['has_more'] != true) break;
        page++;
      }
      if (!mounted) return;
      if (found == null) {
        setState(() => _error = S.of(context).t('dg_notFound'));
        return;
      }
      setState(() {
        _d = found;
        _isAdmin = meta['is_admin'] == true;
        _me = '${meta['me'] ?? ''}';
        _report.text = '${found!['report'] ?? ''}';
        _reco.text = '${found['recommendations'] ?? ''}';
        _error = null;
      });
      if (_isAdmin && _techs.isEmpty) {
        try {
          final t = await api.fn('diagnosticTechnicians');
          if (mounted) setState(() => _techs = jsonList(t));
        } catch (_) {}
      }
      unawaited(_loadPhotos());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadPhotos() async {
    final api = AppScope.of(context).api;
    for (final uri in (_d?['photos'] as List? ?? const []).map((e) => '$e')) {
      if (_photos.containsKey(uri)) continue;
      if (uri.startsWith('http')) {
        _photos[uri] = uri;
        continue;
      }
      try {
        final r = jsonMap(await api.fn('diagnosticPhotoUrl', {'id': widget.id, 'uri': uri}));
        if (r['url'] != null && mounted) setState(() => _photos[uri] = '${r['url']}');
      } catch (_) {}
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body, {String? done}) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, body);
      _changed = true;
      if (mounted) Haptics.success(context);
      messenger.showSnackBar(SnackBar(content: Text(done ?? s.t('set_saved'))));
      await _load();
    } catch (e) {
      if (mounted) {
        Haptics.error(context);
        messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String st) async {
    final s = S.of(context);
    if (st == 'report_sent') {
      // La personne est prévenue : confirmation explicite, et le rapport en cours est envoyé avec.
      if (!await confirmIdentity(context)) return;
      if (!mounted) return;
      await _run('updateDiagnostic', {
        'id': widget.id,
        'values': {'status': st, 'report': _report.text, 'recommendations': _reco.text},
      }, done: s.t('dg_sent'));
      return;
    }
    await _run('updateDiagnostic', {
      'id': widget.id,
      'values': {'status': st},
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d ?? widget.initial;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(s.t('dg_one'))),
        body: _error != null && _d == null
            ? ErrorState(_error!, onRetry: _load)
            : d == null
            ? const Center(child: CircularProgressIndicator())
            : _body(context, s, t, d),
      ),
    );
  }

  Widget _body(BuildContext context, S s, TextTheme t, Map<String, dynamic> d) {
    final assignee = d['assigned_user_id'] as String?;
    final mine = assignee != null && assignee == _me;
    final canEdit = _d != null && (_isAdmin || mine);
    final apiary = jsonMap(d['apiary']);
    final info = <(IconData, String)>[
      if ((d['requester_email'] ?? '').toString().isNotEmpty) (Icons.mail_outline, '${d['requester_email']}'),
      if ((d['apiary_location'] ?? '').toString().isNotEmpty) (Icons.place_outlined, '${d['apiary_location']}'),
      if (d['hive_count'] != null) (Icons.hive_outlined, s.t('dg_hives', {'n': '${d['hive_count']}'})),
      if ((d['colony_type'] ?? '').toString().isNotEmpty) (Icons.bug_report_outlined, '${d['colony_type']}'),
      if (d['profile_kind'] != null) (Icons.badge_outlined, s.t('dg_kind_${d['profile_kind']}')),
      if ((apiary['apiary_name'] ?? '').toString().isNotEmpty) (Icons.yard_outlined, '${apiary['apiary_name']}'),
      (Icons.event_outlined, dateTime(context, DateTime.tryParse('${d['created_date'] ?? ''}'))),
    ];
    return SectionedList(
      splitOnTitles: true,
      children: [
        Text('${d['requester_name'] ?? s.t('dg_someone')}', style: t.headlineSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            Chip(label: Text(s.t('dg_st_${d['status']}'))),
            Chip(
              avatar: const Icon(Icons.person_outline, size: 18),
              label: Text(d['assignee_name'] == null ? s.t('dg_free') : '${d['assignee_name']}'),
            ),
          ],
        ),
        ListGroup(
          title: s.t('dg_request'),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText('${d['description'] ?? ''}', style: t.bodyLarge),
            ),
            for (final (icon, text) in info) CompactTile(icon: icon, title: text),
          ],
        ),
        if (_photos.isNotEmpty) ...[
          SectionTitle(s.t('dg_photos')),
          SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final url in _photos.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Semantics(button: true, label: S.of(context).t('a11y_openPhoto'), child: GestureDetector(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(url))),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.m),
                        child: Image.network(url, width: 120, height: 120, fit: BoxFit.cover),
                      ),
                    )),
                  ),
              ],
            ),
          ),
        ],
        // Attribution.
        SectionTitle(s.t('dg_assign')),
        if (_isAdmin)
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: const Key('dg-assignee'),
            initialValue: _techs.any((x) => x['id'] == assignee) ? assignee : null,
            decoration: InputDecoration(labelText: s.t('dg_tech')),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(s.t('dg_free'))),
              for (final x in _techs) DropdownMenuItem<String?>(value: '${x['id']}', child: Text('${x['name']}')),
            ],
            onChanged: _busy ? null : (v) => _run('diagnosticAssign', {'id': widget.id, 'assignee': v}),
          )
        else if (assignee == null)
          FilledButton.icon(
            key: const Key('dg-take'),
            onPressed: _busy || _me == null ? null : () => _run('diagnosticAssign', {'id': widget.id, 'assignee': _me}),
            icon: const Icon(Icons.pan_tool_alt_outlined),
            label: Text(s.t('dg_take')),
          )
        else if (mine)
          OutlinedButton.icon(
            key: const Key('dg-release'),
            onPressed: _busy ? null : () => _run('diagnosticAssign', {'id': widget.id, 'assignee': null}),
            icon: const Icon(Icons.undo),
            label: Text(s.t('dg_release')),
          )
        else
          Text(s.t('dg_otherTech'), style: t.bodySmall),
        // Statut, rapport, recommandations.
        SectionTitle(s.t('dg_followUp')),
        if (!canEdit)
          Text(s.t('dg_readOnly'), style: t.bodySmall)
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final st in kDiagStatuses)
                ChoiceChip(
                  key: Key('dg-status-$st'),
                  label: Text(s.t('dg_st_$st')),
                  selected: d['status'] == st,
                  onSelected: _busy || d['status'] == st ? null : (_) => _setStatus(st),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('dg-report'),
            controller: _report,
            minLines: 4,
            maxLines: 14,
            maxLength: 20000,
            decoration: InputDecoration(labelText: s.t('dg_report')),
          ),
          TextField(
            key: const Key('dg-reco'),
            controller: _reco,
            minLines: 3,
            maxLines: 10,
            maxLength: 20000,
            decoration: InputDecoration(labelText: s.t('dg_reco')),
          ),
          FilledButton.icon(
            key: const Key('dg-save'),
            onPressed: _busy
                ? null
                : () => _run('updateDiagnostic', {
                    'id': widget.id,
                    'values': {'report': _report.text, 'recommendations': _reco.text},
                  }),
            icon: const Icon(Icons.save_outlined),
            label: Text(s.t('save')),
          ),
          const SizedBox(height: 8),
          Text(s.t('dg_sendHint'), style: t.bodySmall),
        ],
      ],
    );
  }
}
