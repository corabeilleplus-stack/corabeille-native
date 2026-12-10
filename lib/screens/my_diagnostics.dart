// Diagnostics de ruches (apprenants et apiculteurs) dans l'application : mêmes fonctions que le
// site. myDiagnostics liste les demandes et leurs rapports ; diagnosticPhotoUpload donne un
// emplacement signé (seau diagnostic-photos, rangé chez la personne) ; requestDiagnostic
// enregistre la demande avec les photos. Le serveur vérifie le profil (apprenant, apiculteur).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';

class MyDiagnosticsScreen extends StatefulWidget {
  const MyDiagnosticsScreen({super.key});
  @override
  State<MyDiagnosticsScreen> createState() => _MyDiagnosticsScreenState();
}

class _MyDiagnosticsScreenState extends State<MyDiagnosticsScreen> {
  List<Map<String, dynamic>>? _items;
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
      final r = jsonList(await AppScope.of(context).api.fn('myDiagnostics', {}));
      if (mounted) setState(() => (_items = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _new() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _DiagnosticForm()),
    );
    if (done == true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t('md_sent'))));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('md_title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('md-new'),
        onPressed: _new,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: Text(s.t('md_new')),
      ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      Text(s.t('md_hint'), style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      if (items.isEmpty) EmptyState(s.t('md_none'), icon: Icons.hive_outlined),
                      for (final d in items)
                        Card(
                          key: Key('md-${d['id']}'),
                          child: ExpansionTile(
                            leading: const Icon(Icons.hive_outlined),
                            title: Text('${d['description'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text([
                              s.has('md_s_${d['status']}') ? s.t('md_s_${d['status']}') : '${d['status'] ?? ''}',
                              dateTime(context, DateTime.tryParse('${d['created_date'] ?? ''}')),
                            ].join(' · ')),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            expandedCrossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if ('${d['report'] ?? ''}'.isNotEmpty) ...[
                                Text(s.t('md_report'), style: Theme.of(context).textTheme.titleSmall),
                                SelectableText('${d['report']}'),
                              ],
                              if ('${d['recommendations'] ?? ''}'.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(s.t('md_reco'), style: Theme.of(context).textTheme.titleSmall),
                                SelectableText('${d['recommendations']}'),
                              ],
                              if ('${d['report'] ?? ''}'.isEmpty) Text(s.t('md_waiting')),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _DiagnosticForm extends StatefulWidget {
  const _DiagnosticForm();
  @override
  State<_DiagnosticForm> createState() => _DiagnosticFormState();
}

class _DiagnosticFormState extends State<_DiagnosticForm> {
  final _desc = TextEditingController();
  final _place = TextEditingController();
  final _hives = TextEditingController();
  final _colony = TextEditingController();
  final _photos = <String>[];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_desc, _place, _hives, _colony]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/png', 'image/webp'}, maxBytes: 10 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => (_busy = true, _error = null));
    try {
      final t = jsonMap(await api.fn('diagnosticPhotoUpload', {'content_type': m.type}));
      await uploadToSlot(api, {'bucket': 'diagnostic-photos', 'path': t['path'], 'token': t['token']}, m);
      if (mounted) setState(() => _photos.add('${t['uri']}'));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final api = AppScope.of(context).api;
    final nav = Navigator.of(context);
    setState(() => (_busy = true, _error = null));
    try {
      final me = await api.me();
      final hives = int.tryParse(_hives.text.trim());
      await api.fn('requestDiagnostic', {
        'requester_email': me.email ?? '',
        'requester_name': (me.fullName ?? '').trim().isEmpty ? (me.email ?? '') : me.fullName,
        'description': _desc.text.trim(),
        if (_place.text.trim().isNotEmpty) 'apiary_location': _place.text.trim(),
        'hive_count': ?hives,
        if (_colony.text.trim().isNotEmpty) 'colony_type': _colony.text.trim(),
        if (_photos.isNotEmpty) 'photos': _photos,
      });
      nav.pop(true);
    } catch (e) {
      if (mounted) setState(() => (_busy = false, _error = errorText(context, e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ready = _desc.text.trim().length >= 3 && !_busy;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('md_new'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('md-desc'),
            controller: _desc,
            minLines: 4,
            maxLines: 10,
            maxLength: 20000,
            decoration: InputDecoration(labelText: s.t('md_desc')),
            onChanged: (_) => setState(() {}),
          ),
          TextField(controller: _place, maxLength: 2000, decoration: InputDecoration(labelText: s.t('md_place'))),
          TextField(
            controller: _hives,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('md_hives')),
          ),
          const SizedBox(height: 8),
          TextField(controller: _colony, maxLength: 200, decoration: InputDecoration(labelText: s.t('md_colony'))),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const Key('md-photo'),
                onPressed: _busy || _photos.length >= 20 ? null : _addPhoto,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(s.t('up_addPhoto')),
              ),
              if (_photos.isNotEmpty) Text(s.t('b_mediaCount', {'n': '${_photos.length}'})),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          FilledButton(key: const Key('md-submit'), onPressed: ready ? _submit : null, child: Text(s.t('md_send'))),
        ],
      ),
    );
  }
}
