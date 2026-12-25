// Mes inscriptions aux événements d'organisation et mes attestations (lot N4, 25/12/2026) : mêmes
// fonctions serveur que le site (orgMyRegistrations, orgMyRegistration, orgParticipantPayStart,
// orgRegistrationCancel, orgPostponeRefund, myAttestations). Le serveur décide de tout : lien en
// ligne donné seulement à un inscrit confirmé, séance annulée signalée, choix après un report jusqu'à
// sa date limite, remboursement sur le Mobile Money qui a payé.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import '../ui/qr_view.dart';

const _kSite = 'https://corabeille.com';

/// Liste : tous les événements d'organisation du membre (ils restent sur son profil).
class MyOrgRegistrationsScreen extends StatefulWidget {
  const MyOrgRegistrationsScreen({super.key});
  @override
  State<MyOrgRegistrationsScreen> createState() => _MyOrgRegistrationsScreenState();
}

class _MyOrgRegistrationsScreenState extends State<MyOrgRegistrationsScreen> {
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
      final d = await AppScope.of(context).api.fn('orgMyRegistrations', {});
      if (mounted) setState(() => (_items = jsonList(d), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('or_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (items.isEmpty) EmptyState(s.t('or_none'), icon: Icons.event_available_outlined),
                  AdaptiveCards(children: [
                    for (final r in items)
                      Card(
                        key: Key('or-${r['id']}'),
                        child: ListTile(
                          leading: const Icon(Icons.event_available_outlined),
                          title: Text('${r['title'] ?? ''}'),
                          subtitle: Text([
                            if (r['starts_at'] != null) dateTime(context, DateTime.tryParse('${r['starts_at']}')),
                            s.t('or_st_${r['status'] ?? 'pending'}'),
                          ].join(' · ')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/mon-inscription/${r['id']}'),
                        ),
                      ),
                  ]),
                ],
              ),
            ),
    );
  }
}

/// Page d'une inscription (par son identifiant ; la personne connectée doit en être l'inscrite).
class OrgRegistrationScreen extends StatefulWidget {
  const OrgRegistrationScreen({super.key, required this.id});
  final String id;
  @override
  State<OrgRegistrationScreen> createState() => _OrgRegistrationScreenState();
}

class _OrgRegistrationScreenState extends State<OrgRegistrationScreen> {
  Map<String, dynamic>? _r;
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
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgMyRegistration', {'id': widget.id}));
      if (mounted) setState(() => (_r = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<bool> _confirm(String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(S.of(c).t('or_back'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      ) ==
      true;

  Future<void> _pay() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final title = '${jsonMap(_r?['program'])['title'] ?? ''}';
    try {
      final p = jsonMap(await api.fn('orgParticipantPayStart', {'beneficiary_id': widget.id}));
      final amount = asIntOrNull(p['amount_xof']) ?? 0;
      final ctx = '${p['context'] ?? ''}';
      if (!mounted || amount <= 0 || ctx.isEmpty) return;
      final ok = await payWithMobileMoney(
        context,
        amount: amount,
        partnerId: ctx,
        description: title,
        // Le serveur confirme lui-même (rappel signé de pawaPay revérifié) : on relit l'inscription
        // jusqu'à voir « payé », sans jamais le déclarer ici.
        confirm: (_) async {
          for (var i = 0; i < 8; i++) {
            final r = jsonMap(await api.fn('orgMyRegistration', {'id': widget.id}));
            if (r['pay_status'] != 'due') return;
            await Future<void>.delayed(const Duration(seconds: 3));
          }
          throw Exception(s.t('or_payPending'));
        },
      );
      if (ok == true) await _load();
    } catch (e) {
      if (mounted) _snack(errorText(context, e));
    }
  }

  Future<void> _act(String fn, String confirmText, String yes, String done) async {
    final s = S.of(context);
    if (!await _confirm(confirmText, yes) || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fn, {'id': widget.id}));
      if (!mounted) return;
      _snack(fn == 'orgRegistrationCancel' && r['refund'] == true ? s.t('or_cancelledRefund') : done);
      await _load();
    } catch (e) {
      if (mounted) _snack(errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https') return;
    await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = _r;
    if (_error != null) return Scaffold(appBar: AppBar(), body: Center(child: ErrorState(_error!, onRetry: _load)));
    if (r == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final p = jsonMap(r['program']);
    final cancelled = p['cancelled'] == true;
    final active = ['pending', 'approved'].contains(r['status']) && !cancelled;
    final att = jsonMap(r['attestation']);
    final postpone = DateTime.tryParse('${r['postpone_until'] ?? ''}');
    final updates = jsonList(r['updates']);
    final sessions = jsonList(r['sessions']);
    return Scaffold(
      appBar: AppBar(title: Text('${p['title'] ?? ''}')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (p['organiser'] != null) Text(s.t('or_by', {'o': '${p['organiser']}'})),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip(label: Text(cancelled ? s.t('or_programCancelled') : s.t('or_st_${r['status'] ?? 'pending'}'))),
              if (jsonMap(r['offer'])['label'] != null) Chip(label: Text('${jsonMap(r['offer'])['label']}')),
            ]),
            if (cancelled && p['cancel_reason'] != null) Text('${p['cancel_reason']}'),
            if (active && r['pay_status'] == 'due')
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.t('or_toPay', {'a': fcfa(context, asIntOrNull(r['amount_xof']))})),
                    const SizedBox(height: 8),
                    FilledButton(key: const Key('or-pay'), onPressed: _busy ? null : _pay, child: Text(s.t('or_pay'))),
                  ]),
                ),
              ),
            if (active && postpone != null)
              Card(
                key: const Key('or-postpone'),
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.t('or_postponeTitle'), style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(s.t('or_postponeText', {'d': dateTime(context, postpone)})),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _act('orgPostponeRefund', s.t('or_postponeConfirm'), s.t('or_postponeYes'), s.t('or_postponeDone')),
                      child: Text(s.t('or_postponeRefund')),
                    ),
                  ]),
                ),
              ),
            if (['refund_due', 'refunded'].contains(r['pay_status']))
              Card(child: ListTile(leading: const Icon(Icons.currency_exchange), title: Text(s.t('or_pay_${r['pay_status']}')))),
            if (att['code'] != null)
              Card(
                child: ListTile(
                  key: const Key('or-attestation'),
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text(s.t('or_attestation')),
                  subtitle: Text('${att['code']}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/mes-attestations'),
                ),
              ),
            if (updates.isNotEmpty) ...[
              SectionTitle(s.t('or_updates')),
              for (final u in updates)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.campaign_outlined),
                    title: Text(s.t('or_kind_${u['kind'] ?? 'notice'}')),
                    subtitle: Text([
                      dateTime(context, DateTime.tryParse('${u['created_at'] ?? ''}')),
                      if (u['text'] != null) '${u['text']}',
                      if (jsonMap(u['after'])['starts_at'] != null)
                        dateTime(context, DateTime.tryParse('${jsonMap(u['after'])['starts_at']}')),
                      if (jsonMap(u['after'])['place_label'] != null) '${jsonMap(u['after'])['place_label']}',
                    ].join(' · ')),
                  ),
                ),
            ],
            SectionTitle(s.t('or_programme')),
            for (final x in sessions) _SessionCard(x: x, onOpen: _open),
            if (active) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('or-cancel'),
                icon: const Icon(Icons.event_busy_outlined),
                onPressed: _busy
                    ? null
                    : () => _act('orgRegistrationCancel', s.t('or_cancelConfirm'), s.t('or_cancelYes'), s.t('or_cancelled')),
                label: Text(s.t('or_cancel')),
              ),
              const SizedBox(height: 4),
              Text(s.t('or_cancelText'), style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.x, required this.onOpen});
  final Map<String, dynamic> x;
  final Future<void> Function(String) onOpen;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final start = DateTime.tryParse('${x['starts_at'] ?? ''}');
    if (x['cancelled_at'] != null) {
      return Card(
        key: Key('or-s-${x['id']}'),
        child: ListTile(
          leading: const Icon(Icons.event_busy_outlined),
          title: Text('${x['title'] ?? ''}', style: const TextStyle(decoration: TextDecoration.lineThrough)),
          subtitle: Text([dateTime(context, start), s.t('or_sessionCancelled'), if (x['cancel_reason'] != null) '${x['cancel_reason']}'].join(' · ')),
        ),
      );
    }
    final online = x['mode'] == 'online';
    final lat = x['lat'];
    final lng = x['lng'];
    final place = [x['place_label'], x['address']].where((e) => e != null && '$e'.isNotEmpty).join(', ');
    return Card(
      key: Key('or-s-${x['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${x['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
          Text(dateTime(context, start)),
          if (!online && place.isNotEmpty) Text(place),
          if (x['meet_label'] != null)
            Text(s.t('or_meet', {
              'p': '${x['meet_label']}',
              't': x['meet_at'] != null ? dateTime(context, DateTime.tryParse('${x['meet_at']}')) : '',
            })),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!online && lat != null && lng != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.directions_outlined),
                onPressed: () => onOpen('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
                label: Text(s.t('or_directions')),
              ),
            if (online && x['meeting_url'] != null)
              FilledButton.icon(
                key: Key('or-join-${x['id']}'),
                icon: const Icon(Icons.videocam_outlined),
                onPressed: () => onOpen('${x['meeting_url']}'),
                label: Text(s.t('or_join')),
              ),
            if (online && x['meeting_url'] == null) Text(s.t('or_linkLater'), style: Theme.of(context).textTheme.bodySmall),
          ]),
        ]),
      ),
    );
  }
}

/// Mes attestations : formations de CORABEILLE et événements d'organisation, avec le QR de vérification.
class MyAttestationsScreen extends StatefulWidget {
  const MyAttestationsScreen({super.key});
  @override
  State<MyAttestationsScreen> createState() => _MyAttestationsScreenState();
}

class _MyAttestationsScreenState extends State<MyAttestationsScreen> {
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
      final d = jsonMap(await AppScope.of(context).api.fn('myAttestations', {}));
      if (mounted) setState(() => (_items = jsonList(d['items']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('oa_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (items.isEmpty) EmptyState(s.t('oa_none'), icon: Icons.workspace_premium_outlined),
                  AdaptiveCards(children: [
                    for (final a in items)
                      Card(
                        key: Key('oa-${a['code']}'),
                        child: ExpansionTile(
                          leading: const Icon(Icons.workspace_premium_outlined),
                          title: Text('${a['formation'] ?? ''}'),
                          subtitle: Text([
                            if (a['organiser'] != null) s.t('or_by', {'o': '${a['organiser']}'}),
                            dateTime(context, DateTime.tryParse('${a['issued_at'] ?? ''}'), time: false),
                            '${a['code']}',
                          ].join(' · ')),
                          childrenPadding: const EdgeInsets.all(16),
                          children: [
                            QrView('$_kSite/attestation/${a['code']}', size: 200),
                            const SizedBox(height: 8),
                            Text(s.t('oa_verify'), textAlign: TextAlign.center),
                            TextButton(
                              onPressed: () => launchUrl(Uri.parse('$_kSite/attestation/${a['code']}'), mode: LaunchMode.externalApplication),
                              child: Text(s.t('oa_open')),
                            ),
                          ],
                        ),
                      ),
                  ]),
                ],
              ),
            ),
    );
  }
}
