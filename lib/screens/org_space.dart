// Mon organisation dans l'application (lots N2 et N3, 25/12/2026) : mêmes fonctions serveur que le site.
// - /organisation : orgSpace ; sans organisation, inscription (orgRegister, pièces par orgDocUpload et
//   envoi signé, vérifiées par l'équipe) ; avec, fiche (état, note de l'équipe) et événements ;
// - /organisation/invitation/:jeton : orgInvitePeek, puis acceptation avec son compte (orgInviteAccept)
//   pour une organisation qu'on dirige déjà ou après l'avoir inscrite ;
// - En direct (onglet d'un événement publié) : partage de la position pendant une séance sur place
//   (orgLivePosition toutes les 30 s, écran ouvert, de 3 h avant à 1 h après), arrêt (orgLiveStop),
//   annonces à tous (orgSessionNotice), fil des annonces et changements (orgLiveBoard).
// Créer ou modifier un événement : jamais sur un téléphone (règle du propriétaire, 24/12/2026) ; l'éditeur
// complet (lot N1, org_editor.dart) s'ouvre sur tablette et ordinateur, en lecture sur téléphone.
// Fiche de l'organisation : corrigée par son responsable (orgPartnerUpdate), sur tablette ou ordinateur.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../core/tracking.dart' show CourierTracker;
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import 'org_editor.dart';
import 'org_money.dart';

const _kTypes = ['entreprise', 'ong', 'institution', 'association', 'cooperative', 'organisme'];
const _kDocTypes = {'application/pdf', 'image/jpeg', 'image/png', 'image/webp'};
const _kExt = {'application/pdf': 'pdf', 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp'};

/// Position de l'appareil (remplaçable dans les essais).
Future<Position?> Function() orgCurrentPosition = CourierTracker.currentPosition;

class OrgSpaceScreen extends StatefulWidget {
  const OrgSpaceScreen({super.key});
  @override
  State<OrgSpaceScreen> createState() => _OrgSpaceScreenState();
}

class _OrgSpaceScreenState extends State<OrgSpaceScreen> {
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
      final d = jsonMap(await AppScope.of(context).api.fn('orgSpace', {}));
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final partners = jsonList(d?['partners']);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('os_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (partners.isEmpty) OrgRegisterForm(onDone: (_) => _load()),
                  for (final p in partners) _PartnerBlock(partner: p, reload: _load),
                ],
              ),
            ),
    );
  }
}

class _PartnerBlock extends StatelessWidget {
  const _PartnerBlock({required this.partner, required this.reload});
  final Map<String, dynamic> partner;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ambassador = partner['org_tier'] == 'ambassador';
    final programs = jsonList(partner['programs']);
    final live = programs.where((p) => p['status'] == 'published' && p['source'] != 'corabeille').toList();
    final canEdit = orgCanEdit(context);
    final status = '${partner['org_status'] ?? 'pending'}';
    final canCreate = canEdit && ['pending', 'approved'].contains(status) && ['owner', 'manager'].contains(partner['my_role']);
    final canFix = canEdit && partner['my_role'] == 'owner' && ['pending', 'rejected', 'approved'].contains(status);
    Future<void> open(Widget w) async {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
      await reload();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        key: Key('os-partner-${partner['id']}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${partner['name'] ?? ''}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip(label: Text(s.t('os_status_$status'))),
              Chip(label: Text(ambassador ? s.t('os_ambassador') : s.t('os_temporary'))),
            ]),
            if (partner['review_note'] != null) Text('${partner['review_note']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: OutlinedButton.icon(
                key: Key('os-money-${partner['id']}'),
                icon: const Icon(Icons.account_balance_wallet_outlined),
                onPressed: () => open(OrgMoneyScreen(partnerId: '${partner['id']}')),
                label: Text(s.t('os_money')),
              ),
            ),
            if (canFix)
              OutlinedButton.icon(
                key: Key('os-fix-${partner['id']}'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => open(Scaffold(
                  appBar: AppBar(title: Text(s.t('os_fixTitle'))),
                  body: Builder(
                    builder: (c) => ListView(padding: const EdgeInsets.all(12), children: [
                      OrgRegisterForm(partner: partner, onDone: (_) => Navigator.of(c).pop()),
                    ]),
                  ),
                )),
                label: Text(s.t('os_fix')),
              )
            else if (!canEdit)
              Text(s.t('os_editLater'), style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
      // Offrir des places sur une formation ou un événement de CORABEILLE (parité du 28/12/2026).
      if (canCreate)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: Key('os-sponsor-${partner['id']}'),
            icon: const Icon(Icons.volunteer_activism_outlined),
            onPressed: () => open(OrgSponsorCreateScreen(partner: partner)),
            label: Text(s.t('osp_open')),
          ),
        ),
      SectionTitle(
        s.t('os_events'),
        trailing: canCreate
            ? FilledButton.icon(
                key: Key('os-create-${partner['id']}'),
                icon: const Icon(Icons.add),
                onPressed: () => open(OrgEventCreateScreen(partner: partner)),
                label: Text(s.t('os_create')),
              )
            : null,
      ),
      if (!canEdit) Text(s.t('os_moreOnComputer'), style: Theme.of(context).textTheme.bodySmall),
      if (programs.isEmpty) EmptyState(s.t('os_noEvents'), icon: Icons.event_outlined),
      for (final p in programs)
        Card(
          key: Key('os-edit-${p['id']}'),
          child: ListTile(
            leading: Icon(p['source'] == 'corabeille' ? Icons.volunteer_activism_outlined : Icons.event_outlined),
            title: Text('${p['title'] ?? ''}'),
            subtitle: Text(s.t('ox_status_${p['status'] ?? 'draft'}')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(OrgProgramEditorScreen(partnerId: '${partner['id']}', programId: '${p['id']}')),
          ),
        ),
      SectionTitle(s.t('os_live')),
      if (live.isEmpty) EmptyState(s.t('os_noLive'), icon: Icons.sensors_outlined),
      for (final p in live)
        Card(
          key: Key('os-prog-${p['id']}'),
          child: ListTile(
            leading: const Icon(Icons.sensors_outlined),
            title: Text('${p['title'] ?? ''}'),
            subtitle: Text(jsonList(p['sessions']).isEmpty
                ? ''
                : dateTime(context, DateTime.tryParse('${jsonList(p['sessions']).first['starts_at'] ?? ''}'))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrgLiveScreen(program: p))),
          ),
        ),
      const SizedBox(height: 16),
    ]);
  }
}

/// Inscription d'une organisation (pièces vérifiées par l'équipe, comme pour toutes).
class OrgRegisterForm extends StatefulWidget {
  const OrgRegisterForm({super.key, required this.onDone, this.partner});
  final void Function(Map<String, dynamic> result) onDone;

  /// Fiche existante à corriger (responsable seulement) : orgPartnerUpdate au lieu d'orgRegister.
  final Map<String, dynamic>? partner;
  @override
  State<OrgRegisterForm> createState() => _OrgRegisterFormState();
}

class _OrgRegisterFormState extends State<OrgRegisterForm> {
  final _c = {for (final k in ['name', 'city', 'contact_name', 'contact_phone', 'contact_email', 'description', 'ifu', 'rccm']) k: TextEditingController()};
  String _type = 'entreprise';
  final List<String> _docs = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.partner;
    if (p == null) return;
    for (final k in ['name', 'city', 'contact_name', 'contact_phone', 'contact_email', 'description']) {
      _c[k]!.text = p[k] == null ? '' : '${p[k]}';
    }
    final legal = jsonMap(p['legal_ids']);
    _c['ifu']!.text = legal['ifu'] == null ? '' : '${legal['ifu']}';
    _c['rccm']!.text = legal['rccm'] == null ? '' : '${legal['rccm']}';
    if (_kTypes.contains(p['type'])) _type = '${p['type']}';
    _docs.addAll([for (final d in (p['documents'] as List?) ?? const []) '$d']);
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _v(String k) => _c[k]!.text.trim();

  Future<void> _addDoc() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _kDocTypes);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('orgDocUpload', {'ext': _kExt[m.type] ?? 'pdf', 'size': m.bytes.length}));
      await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _docs.add('${slot['ref']}'));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final legal = {if (_v('ifu').isNotEmpty) 'ifu': _v('ifu'), if (_v('rccm').isNotEmpty) 'rccm': _v('rccm')};
      final fields = {
        'name': _v('name'),
        'type': _type,
        if (_v('city').isNotEmpty) 'city': _v('city'),
        if (_v('contact_name').isNotEmpty) 'contact_name': _v('contact_name'),
        'contact_phone': _v('contact_phone'),
        'contact_email': _v('contact_email'),
        if (_v('description').isNotEmpty) 'description': _v('description'),
        'legal_ids': legal,
        'documents': _docs,
      };
      final edit = widget.partner;
      final r = jsonMap(await AppScope.of(context).api.fn(
          edit == null ? 'orgRegister' : 'orgPartnerUpdate', edit == null ? fields : {'partner_id': edit['id'], 'fields': fields}));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t(widget.partner == null ? 'os_sent' : 'os_fixed'))));
      widget.onDone(r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String k, {TextInputType? type, int lines = 1}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          key: Key('os-f-$k'),
          controller: _c[k],
          keyboardType: type,
          maxLines: lines,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: S.of(context).t('os_f_$k')),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ready = _v('name').length >= 2 && (_v('ifu').isNotEmpty || _v('rccm').isNotEmpty) && _docs.isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t(widget.partner == null ? 'os_registerTitle' : 'os_fixTitle'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t(widget.partner == null ? 'os_registerIntro' : 'os_fixIntro'), style: Theme.of(context).textTheme.bodySmall),
          _field('name'),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DropdownButtonFormField<String>(
              key: const Key('os-f-type'),
              isExpanded: true,
              initialValue: _type,
              decoration: InputDecoration(labelText: s.t('os_f_type')),
              items: [for (final t in _kTypes) DropdownMenuItem(value: t, child: Text(s.t('os_type_$t')))],
              onChanged: (v) => setState(() => _type = v ?? 'entreprise'),
            ),
          ),
          _field('city'),
          _field('contact_name'),
          _field('contact_phone', type: TextInputType.phone),
          _field('contact_email', type: TextInputType.emailAddress),
          _field('ifu'),
          _field('rccm'),
          _field('description', lines: 3),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('os-doc'),
            icon: const Icon(Icons.attach_file),
            onPressed: _busy ? null : _addDoc,
            label: Text(s.t('os_addDoc')),
          ),
          Text(s.t('os_docs', {'n': '${_docs.length}'}), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          FilledButton(key: const Key('os-send'), onPressed: ready && !_busy ? _send : null, child: Text(s.t(widget.partner == null ? 'os_send' : 'os_fixSend'))),
        ]),
      ),
    );
  }
}

/// Invitation d'une organisation ambassadrice.
class OrgInvitationScreen extends StatefulWidget {
  const OrgInvitationScreen({super.key, required this.token});
  final String token;
  @override
  State<OrgInvitationScreen> createState() => _OrgInvitationScreenState();
}

class _OrgInvitationScreenState extends State<OrgInvitationScreen> {
  Map<String, dynamic>? _peek;
  List<Map<String, dynamic>> _mine = const [];
  Map<String, dynamic>? _done;
  Object? _error;
  bool _started = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final scope = AppScope.of(context);
    try {
      final peek = jsonMap(await scope.api.fn('orgInvitePeek', {'token': widget.token}));
      var mine = <Map<String, dynamic>>[];
      if (scope.auth.signedIn) {
        mine = jsonList(jsonMap(await scope.api.fn('orgSpace', {}))['partners'])
            .where((p) => p['my_role'] == 'owner' && ['pending', 'approved'].contains(p['org_status']))
            .toList();
      }
      if (mounted) setState(() => (_peek = peek, _mine = mine, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _accept(String partnerId) async {
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgInviteAccept', {'token': widget.token, 'partner_id': partnerId}));
      if (mounted) setState(() => _done = r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final peek = _peek;
    final signedIn = AppScope.of(context).auth.signedIn;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('oi_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : peek == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (peek['org_name'] != null) Text(s.t('oi_for', {'o': '${peek['org_name']}'}), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                if (peek['state'] != 'open')
                  Card(key: const Key('oi-state'), child: ListTile(title: Text(s.t('oi_state_${peek['state'] ?? 'unknown'}'))))
                else if (_done != null)
                  Card(
                    key: const Key('oi-done'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_done!['org_tier'] == 'ambassador' ? s.t('oi_doneNow') : s.t('oi_doneLater')),
                        const SizedBox(height: 8),
                        FilledButton(onPressed: () => context.go('/organisation'), child: Text(s.t('oi_continue'))),
                      ]),
                    ),
                  )
                else if (!signedIn) ...[
                  Text(s.t('oi_signIn')),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: () => context.go('/moi'), child: Text(s.t('oe_signInButton'))),
                ] else ...[
                  if (_mine.isNotEmpty) ...[
                    Text(s.t('oi_pick')),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final p in _mine)
                        OutlinedButton(
                          key: Key('oi-accept-${p['id']}'),
                          onPressed: _busy ? null : () => _accept('${p['id']}'),
                          child: Text(s.t('oi_acceptFor', {'o': '${p['name']}'})),
                        ),
                    ]),
                    const SizedBox(height: 16),
                  ],
                  OrgRegisterForm(onDone: (r) {
                    if (r['id'] != null) unawaited(_accept('${r['id']}'));
                  }),
                ],
              ],
            ),
    );
  }
}

/// En direct : jour de l'événement (téléphone, tablette ou ordinateur).
class OrgLiveScreen extends StatefulWidget {
  const OrgLiveScreen({super.key, required this.program, this.onChanged});
  final Map<String, dynamic> program;

  /// Séance changée ou annulée : l'écran appelant relit l'organisation.
  final VoidCallback? onChanged;
  @override
  State<OrgLiveScreen> createState() => _OrgLiveScreenState();
}

class _OrgLiveScreenState extends State<OrgLiveScreen> {
  Map<String, dynamic>? _board;
  Object? _error;
  bool _started = false;
  Timer? _refresh;
  Timer? _share;
  String? _sharing;
  final _text = TextEditingController();
  String? _target;
  bool _busy = false;

  String get _pid => '${widget.program['id']}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      _refresh = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_load()));
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _share?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final b = jsonMap(await AppScope.of(context).api.fn('orgLiveBoard', {'program_id': _pid}));
      if (mounted) setState(() => (_board = b, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool _ended(Map<String, dynamic> x) {
    final end = DateTime.tryParse('${x['ends_at'] ?? ''}');
    return end != null && end.isBefore(DateTime.now());
  }

  /// Écran de changement ou d'annulation ; au retour, l'organisation et le fil sont relus.
  Future<void> _open(Widget screen) async {
    final changed = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => screen));
    if (changed != null && mounted) {
      setState(() {
        final i = _sessions.indexWhere((x) => x['id'] == changed['id']);
        if (i >= 0) _sessions[i] = changed;
      });
      widget.onChanged?.call();
      await _load();
    }
  }

  /// Séances affichées : celles de l'événement, mises à jour après un changement ou une annulation.
  late final List<Map<String, dynamic>> _sessions = jsonList(widget.program['sessions']);

  bool _inWindow(Map<String, dynamic> x) {
    final now = DateTime.now();
    final from = DateTime.tryParse('${x['meet_at'] ?? x['starts_at'] ?? ''}')?.subtract(const Duration(hours: 3));
    final to = DateTime.tryParse('${x['ends_at'] ?? ''}')?.add(const Duration(hours: 1));
    return from != null && to != null && now.isAfter(from) && now.isBefore(to);
  }

  Future<void> _sendPosition(String session) async {
    final p = await orgCurrentPosition();
    if (!mounted) return;
    if (p == null) {
      _stopShare(silent: true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t('ol_noPosition'))));
      return;
    }
    try {
      await AppScope.of(context).api.fn('orgLivePosition', {
        'session_id': session,
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy.isFinite ? p.accuracy.round() : null,
      });
    } catch (e) {
      if (mounted) {
        _stopShare(silent: true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  void _startShare(String session) {
    _share?.cancel();
    setState(() => _sharing = session);
    unawaited(_sendPosition(session));
    _share = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_sendPosition(session)));
  }

  void _stopShare({bool silent = false}) {
    final session = _sharing;
    _share?.cancel();
    _share = null;
    setState(() => _sharing = null);
    if (!silent && session != null) {
      unawaited(AppScope.of(context).api.fn('orgLiveStop', {'session_id': session}).catchError((_) => null));
    }
  }

  Future<void> _notice() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgSessionNotice', {'program_id': _pid, 'session_id': _target, 'text': _text.text.trim()}));
      if (!mounted) return;
      _text.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('ol_sent', {'n': '${r['told'] ?? 0}'}))));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    final sessions = _sessions;
    final active = sessions.where((x) => x['cancelled_at'] == null).toList();
    final canEdit = orgCanEdit(context);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.program['title'] ?? ''}')),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : b == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(s.t('ol_participants', {'n': '${b['participants'] ?? 0}'})),
                SectionTitle(s.t('ol_sessions')),
                for (final x in sessions)
                  Card(
                    key: Key('ol-s-${x['id']}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${x['title'] ?? ''}', style: x['cancelled_at'] != null ? const TextStyle(decoration: TextDecoration.lineThrough) : Theme.of(context).textTheme.titleMedium),
                        Text(dateTime(context, DateTime.tryParse('${x['starts_at'] ?? ''}'))),
                        if (x['cancelled_at'] != null) Text(s.t('or_sessionCancelled'))
                        else if (x['mode'] == 'onsite' && _inWindow(x))
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: _sharing == '${x['id']}'
                                ? FilledButton.tonalIcon(
                                    key: Key('ol-stop-${x['id']}'),
                                    icon: const Icon(Icons.location_off_outlined),
                                    onPressed: _stopShare,
                                    label: Text(s.t('ol_stop')),
                                  )
                                : FilledButton.icon(
                                    key: Key('ol-share-${x['id']}'),
                                    icon: const Icon(Icons.my_location),
                                    onPressed: () => _startShare('${x['id']}'),
                                    label: Text(s.t('ol_share')),
                                  ),
                          )
                        else if (x['mode'] == 'onsite')
                          Text(s.t('ol_windowLater'), style: Theme.of(context).textTheme.bodySmall),
                        // Changer ou annuler la séance (tablette ou ordinateur, comme le site) ; la dernière
                        // séance restante ne s'annule pas ici : c'est l'événement qu'on annule.
                        if (x['cancelled_at'] == null && canEdit && !_ended(x))
                          Wrap(spacing: 8, children: [
                            OutlinedButton(
                              key: Key('ol-change-${x['id']}'),
                              onPressed: () => _open(OrgSessionChangeScreen(session: x)),
                              child: Text(s.t('ol_change')),
                            ),
                            if (active.length > 1)
                              TextButton(
                                key: Key('ol-cancel-${x['id']}'),
                                onPressed: () => _open(OrgSessionCancelScreen(session: x)),
                                child: Text(s.t('ol_cancelSession')),
                              ),
                          ]),
                      ]),
                    ),
                  ),
                if (_sharing != null) Text(s.t('ol_sharingHint'), style: Theme.of(context).textTheme.bodySmall),
                SectionTitle(s.t('ol_noticeTitle')),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  key: const Key('ol-target'),
                  initialValue: _target,
                  decoration: InputDecoration(labelText: s.t('ol_about')),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(s.t('ol_whole'))),
                    for (final x in active) DropdownMenuItem<String?>(value: '${x['id']}', child: Text('${x['title'] ?? ''}')),
                  ],
                  onChanged: (v) => setState(() => _target = v),
                ),
                TextField(
                  key: const Key('ol-text'),
                  controller: _text,
                  maxLength: 500,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.t('ol_message')),
                ),
                FilledButton(key: const Key('ol-send'), onPressed: _text.text.trim().length >= 2 && !_busy ? _notice : null, child: Text(s.t('ol_send'))),
                if (jsonList(b['updates']).isNotEmpty) ...[
                  SectionTitle(s.t('ol_history')),
                  for (final u in jsonList(b['updates']))
                    ListTile(
                      dense: true,
                      title: Text(u['text'] != null ? '${u['text']}' : s.t('or_kind_${u['kind'] ?? 'notice'}')),
                      subtitle: Text('${dateTime(context, DateTime.tryParse('${u['created_at'] ?? ''}'))} · ${s.t('or_kind_${u['kind'] ?? 'notice'}')}'),
                    ),
                ],
                if (!canEdit) ...[
                  const SizedBox(height: 8),
                  Text(s.t('ol_changesOnComputer'), style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
    );
  }
}
