// Événements des organisations dans l'application (lot N4, 25/12/2026) : liste publique des événements
// à venir (orgEventsList), places offertes sur une formation ou un événement de CORABEILLE
// (orgPublicPrograms), page d'un événement (orgProgramPublic) avec inscription (orgParticipantRegister),
// page d'une offre de places avec candidature (orgApply). Dans l'application, on s'inscrit avec son compte
// (l'anti-robot du site n'existe pas ici) ; le serveur vérifie tout : places, formule, compte obligatoire.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../theme.dart';

/// Onglet « Organisations » des directs et événements.
class OrgEventsTab extends StatefulWidget {
  const OrgEventsTab({super.key});
  @override
  State<OrgEventsTab> createState() => _OrgEventsTabState();
}

class _OrgEventsTabState extends State<OrgEventsTab> with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>>? _events;
  List<Map<String, dynamic>> _places = const [];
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
    final api = AppScope.of(context).api;
    try {
      final ev = jsonMap(await api.fn('orgEventsList', {}));
      var places = <Map<String, dynamic>>[];
      try {
        places = jsonList(jsonMap(await api.fn('orgPublicPrograms', {}))['programs'])
            .where((p) => (asIntOrNull(p['seats_left']) ?? 0) > 0)
            .toList();
      } catch (_) {}
      if (mounted) setState(() => (_events = jsonList(ev['events']), _places = places, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = S.of(context);
    final events = _events;
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    if (events == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(s.t('oe_lead'), style: Theme.of(context).textTheme.bodySmall),
          if (events.isEmpty && _places.isEmpty) EmptyState(s.t('oe_none'), icon: Icons.event_outlined),
          AdaptiveCards(children: [
            for (final e in events)
              Card(
                key: Key('oe-${e['slug']}'),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/e/${e['slug']}'),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (e['poster_url'] != null)
                      AspectRatio(aspectRatio: 16 / 9, child: NetImage('${e['poster_url']}', fit: BoxFit.cover)),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${e['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                        if (e['organiser'] != null) Text(s.t('or_by', {'o': '${e['organiser']}'})),
                        Text([
                          dateTime(context, DateTime.tryParse('${e['next_start'] ?? ''}')),
                          if (e['online'] == true) s.t('oe_online') else if (e['place'] != null) '${e['place']}',
                        ].join(' · ')),
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, children: [
                          if (e['free'] == true) Chip(label: Text(s.t('oe_free'))),
                          if (e['price_from'] != null) Chip(label: Text(s.t('oe_from', {'a': fcfa(context, asIntOrNull(e['price_from']))}))),
                          if ((asIntOrNull(e['sessions']) ?? 0) > 1) Chip(label: Text(s.t('oe_sessions', {'n': '${e['sessions']}'}))),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
          if (_places.isNotEmpty) ...[
            SectionTitle(s.t('oe_placesTitle')),
            AdaptiveCards(children: [
              for (final p in _places)
                Card(
                  key: Key('op-${p['id']}'),
                  child: ListTile(
                    leading: const Icon(Icons.volunteer_activism_outlined),
                    title: Text('${p['title'] ?? ''}'),
                    subtitle: Text([
                      if (jsonMap(p['partner'])['name'] != null) s.t('or_by', {'o': '${jsonMap(p['partner'])['name']}'}),
                      if (jsonMap(p['target'])['title'] != null) '${jsonMap(p['target'])['title']}',
                      s.t('oe_left', {'n': '${p['seats_left']}'}),
                    ].join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/places-offertes/${p['id']}'),
                  ),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}

/// Page publique d'un événement d'organisation, avec inscription (compte de l'application).
class OrgEventScreen extends StatefulWidget {
  const OrgEventScreen({super.key, required this.slug});
  final String slug;
  @override
  State<OrgEventScreen> createState() => _OrgEventScreenState();
}

class _OrgEventScreenState extends State<OrgEventScreen> {
  Map<String, dynamic>? _ev;
  Object? _error;
  bool _started = false;
  String? _offer;
  String? _att;
  bool _consent = false;
  bool _busy = false;
  final Map<String, TextEditingController> _answers = {};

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
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final ev = jsonMap(await AppScope.of(context).api.fn('orgProgramPublic', {'slug': widget.slug}));
      final open = _openOffers(ev);
      if (mounted) {
        setState(() {
          _ev = ev;
          _error = null;
          if (open.length == 1) _offer = '${open.first['id']}';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Map<String, dynamic>> _openOffers(Map<String, dynamic> ev) =>
      jsonList(ev['offers']).where((o) => o['seats_left'] == null || (asIntOrNull(o['seats_left']) ?? 0) > 0).toList();

  Future<void> _register() async {
    final s = S.of(context);
    final ev = _ev!;
    setState(() => _busy = true);
    try {
      final answers = {
        for (final e in _answers.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      };
      final r = jsonMap(await AppScope.of(context).api.fn('orgParticipantRegister', {
        'program_id': ev['id'],
        'offer_id': _offer,
        'consent': true,
        if (_att != null) 'attendance': _att,
        if (answers.isNotEmpty) 'answers': answers,
      }));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('oe_registered'))));
      context.push('/mon-inscription/${r['id']}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ev = _ev;
    if (_error != null) return Scaffold(appBar: AppBar(), body: Center(child: ErrorState(_error!, onRetry: _load)));
    if (ev == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final signedIn = AppScope.of(context).auth.signedIn;
    final link = jsonMap(ev['link']);
    final offers = _openOffers(ev);
    final offer = offers.where((o) => '${o['id']}' == _offer).firstOrNull;
    final chooseAtt = ev['attendance'] == 'hybrid' && ev['hybrid_choice'] == 'participant' && offer?['attendance'] == 'any';
    final fields = [for (final k in (ev['collect_fields'] as List? ?? const [])) '$k'];
    for (final k in fields) {
      _answers.putIfAbsent(k, TextEditingController.new);
    }
    final ready = _offer != null && _consent && (!chooseAtt || _att != null);
    return Scaffold(
      appBar: AppBar(title: Text('${ev['title'] ?? ''}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (ev['poster_url'] != null)
            ClipRRect(borderRadius: BorderRadius.circular(Radii.m), child: AspectRatio(aspectRatio: 16 / 9, child: NetImage('${ev['poster_url']}', fit: BoxFit.cover))),
          const SizedBox(height: 8),
          if (ev['organiser'] != null) Text(s.t('or_by', {'o': '${ev['organiser']}'})),
          if ('${ev['description'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${ev['description']}')),
          SectionTitle(s.t('or_programme')),
          for (final x in jsonList(ev['sessions']))
            Card(
              child: ListTile(
                leading: Icon(x['cancelled_at'] != null ? Icons.event_busy_outlined : (x['mode'] == 'online' ? Icons.videocam_outlined : Icons.place_outlined)),
                title: Text('${x['title'] ?? ''}', style: x['cancelled_at'] != null ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
                subtitle: Text([
                  dateTime(context, DateTime.tryParse('${x['starts_at'] ?? ''}')),
                  if (x['cancelled_at'] != null) s.t('or_sessionCancelled')
                  else if (x['mode'] == 'online') s.t('oe_online')
                  else if (x['place_label'] != null) '${x['place_label']}',
                ].join(' · ')),
              ),
            ),
          SectionTitle(s.t('oe_register')),
          if (link['open'] != true)
            Text(s.t('oe_closed'))
          else if (!signedIn)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.t('oe_signIn')),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => context.go('/moi'), child: Text(s.t('oe_signInButton'))),
            ])
          else if (offers.isEmpty)
            Text(s.t('oe_full'))
          else ...[
            RadioGroup<String>(
              groupValue: _offer,
              onChanged: (v) => setState(() => (_offer = v, _att = null)),
              child: Column(children: [
                for (final o in offers)
                  RadioListTile<String>(
                    key: Key('oe-offer-${o['id']}'),
                    value: '${o['id']}',
                    title: Text('${o['label'] ?? ''}'),
                    subtitle: Text([
                      o['nature'] == 'paid' ? fcfa(context, asIntOrNull(o['price_xof'])) : s.t('oe_free'),
                      if (o['seats_left'] != null) s.t('oe_left', {'n': '${o['seats_left']}'}),
                    ].join(' · ')),
                  ),
              ]),
            ),
            if (chooseAtt)
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('oe-att'),
                initialValue: _att,
                decoration: InputDecoration(labelText: s.t('oe_attendance')),
                items: [
                  DropdownMenuItem(value: 'onsite', child: Text(s.t('oe_onsite'))),
                  DropdownMenuItem(value: 'online', child: Text(s.t('oe_online'))),
                ],
                onChanged: (v) => setState(() => _att = v),
              ),
            for (final k in fields)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  key: Key('oe-a-$k'),
                  controller: _answers[k],
                  maxLength: 200,
                  decoration: InputDecoration(labelText: s.has('oe_f_$k') ? s.t('oe_f_$k') : k),
                ),
              ),
            CheckboxListTile(
              key: const Key('oe-consent'),
              value: _consent,
              onChanged: (v) => setState(() => _consent = v == true),
              title: Text(s.t('oe_consent', {'o': '${ev['organiser'] ?? ''}'})),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            FilledButton(key: const Key('oe-submit'), onPressed: ready && !_busy ? _register : null, child: Text(s.t('oe_registerButton'))),
            if (offer?['nature'] == 'paid') Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.t('oe_payAfter'), style: Theme.of(context).textTheme.bodySmall)),
          ],
          const SizedBox(height: 16),
          if (ev['url'] != null)
            TextButton.icon(
              icon: const Icon(Icons.share_outlined),
              onPressed: () => launchUrl(Uri.parse('${ev['url']}'), mode: LaunchMode.externalApplication),
              label: Text(s.t('oe_openSite')),
            ),
        ],
      ),
    );
  }
}

/// Offre de places sur une formation ou un événement de CORABEILLE : candidature avec son compte.
class SponsoredPlaceScreen extends StatefulWidget {
  const SponsoredPlaceScreen({super.key, required this.id});
  final String id;
  @override
  State<SponsoredPlaceScreen> createState() => _SponsoredPlaceScreenState();
}

class _SponsoredPlaceScreenState extends State<SponsoredPlaceScreen> {
  Map<String, dynamic>? _p;
  bool _missing = false;
  Object? _error;
  bool _started = false;
  bool _consent = false;
  bool _busy = false;
  String? _result;
  final Map<String, TextEditingController> _answers = {};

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
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = jsonList(jsonMap(await AppScope.of(context).api.fn('orgPublicPrograms', {}))['programs']);
      final p = list.where((x) => '${x['id']}' == widget.id).firstOrNull;
      if (mounted) setState(() => (_p = p, _missing = p == null, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    try {
      final answers = {
        for (final e in _answers.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      };
      final r = jsonMap(await AppScope.of(context).api.fn('orgApply', {'program_id': widget.id, 'consent': true, 'answers': answers}));
      if (mounted) setState(() => _result = '${r['status'] ?? 'pending'}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Scaffold(appBar: AppBar(), body: Center(child: ErrorState(_error!, onRetry: _load)));
    if (_missing) return Scaffold(appBar: AppBar(), body: Center(child: EmptyState(s.t('op_missing'), icon: Icons.search_off)));
    final p = _p;
    if (p == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final signedIn = AppScope.of(context).auth.signedIn;
    final target = jsonMap(p['target']);
    final fields = [for (final k in (p['collect_fields'] as List? ?? const [])) '$k'].where((k) => !['email', 'phone'].contains(k)).toList();
    for (final k in fields) {
      _answers.putIfAbsent(k, TextEditingController.new);
    }
    final nameOk = !fields.contains('full_name') || (_answers['full_name']?.text.trim().length ?? 0) >= 2;
    return Scaffold(
      appBar: AppBar(title: Text('${p['title'] ?? ''}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (jsonMap(p['partner'])['name'] != null) Text(s.t('op_offeredBy', {'o': '${jsonMap(p['partner'])['name']}'})),
          Card(
            child: ListTile(
              leading: const Icon(Icons.volunteer_activism_outlined),
              title: Text('${target['title'] ?? ''}'),
              subtitle: Text([
                if (target['starts_at'] != null) dateTime(context, DateTime.tryParse('${target['starts_at']}')),
                s.t('oe_left', {'n': '${p['seats_left']}'}),
              ].join(' · ')),
            ),
          ),
          if ('${p['description'] ?? ''}'.isNotEmpty) Text('${p['description']}'),
          const SizedBox(height: 12),
          if (_result != null)
            Card(key: const Key('op-result'), child: ListTile(leading: const Icon(Icons.check_circle_outline), title: Text(s.t('op_result_$_result'))))
          else if (!signedIn)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.t('op_account')),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => context.go('/moi'), child: Text(s.t('oe_signInButton'))),
            ])
          else ...[
            for (final k in fields)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  key: Key('op-a-$k'),
                  controller: _answers[k],
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.has('oe_f_$k') ? s.t('oe_f_$k') : k),
                ),
              ),
            CheckboxListTile(
              key: const Key('op-consent'),
              value: _consent,
              onChanged: (v) => setState(() => _consent = v == true),
              title: Text(s.t('oe_consent', {'o': '${jsonMap(p['partner'])['name'] ?? ''}'})),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            FilledButton(key: const Key('op-submit'), onPressed: _consent && nameOk && !_busy ? _apply : null, child: Text(s.t('op_apply'))),
          ],
        ],
      ),
    );
  }
}
