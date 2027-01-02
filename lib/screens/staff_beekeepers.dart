// Profils apiculteurs à vérifier (parité du 28/12/2026) : même page que le site (/admin/apiculteurs).
// Un membre devient apiculteur à la fin d'une formation CORABEILLE, ou quand son rucher est vérifié.
// Visite sur place : administration ou technicien terrain ; décision : ces rôles et le responsable
// académique (vérifiés par le serveur). Preuves visibles par liens temporaires.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

const kBeekeeperReviewRoles = {'admin', 'field_technician', 'academic_manager'};

class StaffBeekeepersScreen extends StatefulWidget {
  const StaffBeekeepersScreen({super.key});
  @override
  State<StaffBeekeepersScreen> createState() => _StaffBeekeepersScreenState();
}

class _StaffBeekeepersScreenState extends State<StaffBeekeepersScreen> {
  String _status = 'pending';
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    setState(() => (_d = null, _error = null));
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('beekeeperBoard', {'status': _status}));
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bkr_title'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('bkr_intro'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final k in ['pending', 'validated', 'rejected', 'revoked'])
              ChoiceChip(
                key: Key('bkr-tab-$k'),
                label: Text(s.t('bkr_st_$k')),
                selected: _status == k,
                onSelected: (_) {
                  setState(() => _status = k);
                  unawaited(_load());
                },
              ),
          ]),
          const SizedBox(height: 8),
          if (_error != null) ErrorState(_error!, onRetry: _load),
          if (_error == null && d == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (d != null && jsonList(d['items']).isEmpty) EmptyState(s.t('bkr_none')),
          if (d != null)
            for (final i in jsonList(d['items'])) _BeekeeperRequest(key: Key('bkr-${i['user_id']}'), item: i, canVisit: d['can_visit'] == true, onDone: _load),
        ]),
      ),
    );
  }
}

class _BeekeeperRequest extends StatefulWidget {
  const _BeekeeperRequest({super.key, required this.item, required this.canVisit, required this.onDone});
  final Map<String, dynamic> item;
  final bool canVisit;
  final Future<void> Function() onDone;
  @override
  State<_BeekeeperRequest> createState() => _BeekeeperRequestState();
}

class _BeekeeperRequestState extends State<_BeekeeperRequest> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _act(String fn, Map<String, dynamic> data, String done) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, data);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t(done))));
      _note.clear();
      await widget.onDone();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final i = widget.item;
    final p = i['person'] is Map ? jsonMap(i['person']) : const <String, dynamic>{};
    final status = '${i['status']}';
    final rucher = i['basis'] == 'rucher';
    final visited = i['visit_confirmed_at'] != null;
    final note = _note.text.trim();
    final uid = i['user_id'];
    final photos = jsonList(i['photos']).where((f) => f['url'] != null).toList();
    final docs = jsonList(i['documents']).where((f) => f['url'] != null).toList();
    final contact = [p['email'], p['phone'], p['location']].where((x) => x != null && '$x'.isNotEmpty).join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${p['full_name'] ?? s.t('bkr_member')}', style: Theme.of(context).textTheme.titleMedium),
            Chip(label: Text(s.t(rucher ? 'bkr_byApiary' : 'bkr_byFormation'))),
            Chip(label: Text(s.t('bkr_st_$status'))),
          ]),
          Text(s.t('bkr_sentOn', {'who': contact, 'date': dateTime(context, DateTime.tryParse('${i['submitted_at']}')?.toLocal())}),
              style: Theme.of(context).textTheme.bodySmall),
          if (rucher) ...[
            const SizedBox(height: 6),
            Text([if (i['apiary_name'] != null) '${i['apiary_name']}', s.t('bkr_hives', {'n': '${i['hive_count'] ?? 0}'})].join(' · ')),
            if (i['lat'] != null && i['lng'] != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: Key('bkr-map-$uid'),
                  icon: const Icon(Icons.place_outlined),
                  onPressed: () => launchUrl(Uri.parse('https://www.openstreetmap.org/?mlat=${i['lat']}&mlon=${i['lng']}#map=17/${i['lat']}/${i['lng']}'), mode: LaunchMode.externalApplication),
                  label: Text('${s.t('bkr_map')}${i['gps_accuracy_m'] != null ? ' (± ${(i['gps_accuracy_m'] as num).round()} m)' : ''}'),
                ),
              ),
            if (photos.isNotEmpty)
              SizedBox(
                height: 90,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final f in photos)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () => launchUrl(Uri.parse('${f['url']}'), mode: LaunchMode.externalApplication),
                        child: Semantics(label: s.t('bkr_photo'), child: NetImage('${f['url']}', height: 90, width: 120)),
                      ),
                    ),
                ]),
              ),
            Wrap(spacing: 6, children: [
              for (final f in docs)
                ActionChip(
                  avatar: const Icon(Icons.description_outlined, size: 18),
                  label: const Text('Document'),
                  onPressed: () => launchUrl(Uri.parse('${f['url']}'), mode: LaunchMode.externalApplication),
                ),
            ]),
            Text(
              visited
                  ? s.t('bkr_visited', {'date': dateTime(context, DateTime.tryParse('${i['visit_confirmed_at']}')?.toLocal()), 'note': i['visit_note'] != null ? ' : ${i['visit_note']}' : ''})
                  : s.t('bkr_notVisited'),
              style: TextStyle(color: visited ? Status.success(context) : null),
            ),
          ],
          if (i['review_note'] != null) Text(s.t('bkr_reason', {'r': '${i['review_note']}'}), style: Theme.of(context).textTheme.bodySmall),
          if (status == 'pending' || status == 'validated') ...[
            const Divider(),
            TextField(
              key: Key('bkr-note-$uid'),
              controller: _note,
              maxLines: 2,
              maxLength: 2000,
              decoration: InputDecoration(labelText: s.t(status == 'pending' ? 'bkr_noteVisit' : 'bkr_noteRevoke')),
              onChanged: (_) => setState(() {}),
            ),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (status == 'pending' && rucher && !visited && widget.canVisit)
                OutlinedButton.icon(
                  key: Key('bkr-visit-$uid'),
                  icon: const Icon(Icons.place_outlined),
                  onPressed: _busy ? null : () => _act('beekeeperConfirmVisit', {'user_id': uid, if (note.isNotEmpty) 'note': note}, 'bkr_visitDone'),
                  label: Text(s.t('bkr_visit')),
                ),
              if (status == 'pending') ...[
                FilledButton(
                  key: Key('bkr-validate-$uid'),
                  onPressed: _busy || (rucher && !visited) ? null : () => _act('beekeeperReview', {'user_id': uid, 'decision': 'validated'}, 'bkr_validated'),
                  child: Text(s.t('bkr_validate')),
                ),
                TextButton(
                  key: Key('bkr-reject-$uid'),
                  onPressed: _busy || note.isEmpty ? null : () => _act('beekeeperReview', {'user_id': uid, 'decision': 'rejected', 'note': note}, 'bkr_rejected'),
                  child: Text(s.t('bkr_reject')),
                ),
              ],
              if (status == 'validated')
                TextButton(
                  key: Key('bkr-revoke-$uid'),
                  onPressed: _busy || note.isEmpty ? null : () => _act('beekeeperReview', {'user_id': uid, 'decision': 'revoked', 'note': note}, 'bkr_revoked'),
                  child: Text(s.t('bkr_revoke')),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
