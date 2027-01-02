// Billets d'événement côté participant, dans l'application (14/12/2026, plan unifié, lot 1) :
// même circuit que le site (EventTickets, TicketPage, TicketEntry, EventInvitation) :
// - fiche d'un événement : réservé aux membres ou ouvert à tous (eventAccessGet), catégories et
//   places restantes (eventTicketing), réservation (ticketReserve, en une fois ou en plusieurs
//   fois selon l'échéancier), invitations personnelles d'un membre (eventInviteCreate/Revoke) ;
// - billet (/billet/<id ou jeton>) : état, échéances, paiement Mobile Money (ticketPayNext puis
//   ticketConfirmPayment), QR du billet pour l'équipe, badge d'entrée au code changeant toutes les
//   30 s (ticketBadge) ;
// - entrée par le QR affiché à la porte (/entree/<événement>?k=…, entrySelf) ;
// - mes billets (myTickets) ; invitation reçue (/invitation-evenement/<jeton>, eventInviteAccept).
// Le serveur décide de tout (droits, places, montants, statut payé).
import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/live_sync.dart' show appInForeground;
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import '../ui/qr_view.dart';
import '../theme.dart';

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

// ── Section billets de la fiche d'un événement ──────────────────────────────────────────────

class EventTicketsSection extends StatefulWidget {
  const EventTicketsSection({super.key, required this.eventId});
  final String eventId;
  @override
  State<EventTicketsSection> createState() => _EventTicketsSectionState();
}

class _EventTicketsSectionState extends State<EventTicketsSection> {
  Map<String, dynamic>? _access;
  Map<String, dynamic>? _ticketing;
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
    final api = AppScope.of(context).api;
    try {
      final a = jsonMap(await api.fn('eventAccessGet', {'evenement_id': widget.eventId}));
      final t = jsonMap(await api.fn('eventTicketing', {'evenement_id': widget.eventId}));
      if (mounted) {
        setState(() {
          _access = a;
          _ticketing = t;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _ticketing = {'ready': false});
    }
  }

  Future<void> _reserve(Map<String, dynamic> type) async {
    final scope = AppScope.of(context);
    final s = S.of(context);
    if (!scope.auth.signedIn) {
      _snack(context, s.t('tk_signIn'));
      context.push('/connexion');
      return;
    }
    final hasPlan = type['installments_allowed'] == true && _ticketing?['schedule'] != null;
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ReserveSheet(type: type, installments: hasPlan),
    );
    if (v == null || !mounted) return;
    try {
      final r = jsonMap(await scope.api.fn('ticketReserve', v));
      if (!mounted) return;
      _snack(context, r['status'] == 'paid' ? s.t('tk_ready') : s.t('tk_reserved'));
      context.push('/billet/${r['id']}');
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = _ticketing;
    final a = _access;
    if (t == null || t['ready'] == false || t['enabled'] == false && t['over'] != true) return const SizedBox.shrink();
    if (t['over'] == true) return Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('tk_over')));
    final members = a?['audience'] == 'members';
    final canRegister = a?['can_register'] != false;
    final types = jsonList(t['types']);
    final invites = a?['invites'] is Map ? jsonMap(a!['invites']) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        SectionTitle(s.t('tk_title')),
        if (members) Text(s.t(canRegister ? 'tk_membersOk' : (a?['signed_in'] == true ? 'tk_membersComplete' : 'tk_membersSignIn'))),
        if (!canRegister && a?['signed_in'] == true)
          TextButton(onPressed: () => context.push('/compte'), child: Text(s.t('tk_completeAccount'))),
        if (canRegister)
          for (final ty in types)
            Card(
              key: Key('tk-type-${ty['id']}'),
              child: ListTile(
                title: Text('${ty['label'] ?? ''}'),
                subtitle: Text([
                  (asIntOrNull(ty['price_xof']) ?? 0) == 0 ? s.t('free') : fcfa(context, asIntOrNull(ty['price_xof']) ?? 0),
                  s.t('tk_left', {'n': '${ty['seats_left'] ?? 0}'}),
                  if (ty['installments_allowed'] == true && t['schedule'] != null) s.t('tk_installmentsOk'),
                ].join(' · ')),
                trailing: FilledButton(
                  key: Key('tk-reserve-${ty['id']}'),
                  onPressed: (asIntOrNull(ty['seats_left']) ?? 0) <= 0 ? null : () => _reserve(ty),
                  child: Text((asIntOrNull(ty['seats_left']) ?? 0) <= 0 ? s.t('tk_full') : s.t('tk_take')),
                ),
              ),
            ),
        if (invites != null) _MyInvites(eventId: widget.eventId, invites: invites, onChange: _load),
      ],
    );
  }
}

class _ReserveSheet extends StatefulWidget {
  const _ReserveSheet({required this.type, required this.installments});
  final Map<String, dynamic> type;
  final bool installments;
  @override
  State<_ReserveSheet> createState() => _ReserveSheetState();
}

class _ReserveSheetState extends State<_ReserveSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  String _plan = 'full';
  String? _error;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_filled) {
      _filled = true;
      unawaited(() async {
        try {
          final me = await AppScope.of(context).api.me();
          if (!mounted) return;
          _name.text = me.fullName ?? '';
          _email.text = me.email ?? '';
          _phone.text = me.phone ?? '';
        } catch (_) {}
      }());
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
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
            Text(s.t('tk_reserveTitle', {'t': '${widget.type['label'] ?? ''}'}), style: Theme.of(context).textTheme.titleMedium),
            TextField(key: const Key('tk-name'), controller: _name, decoration: InputDecoration(labelText: s.t('tk_name'))),
            TextField(key: const Key('tk-email'), controller: _email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: s.t('tk_email'))),
            TextField(key: const Key('tk-phone'), controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: s.t('tk_phone'))),
            if (widget.installments) ...[
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'full', label: Text(s.t('tk_planFull'))),
                  ButtonSegment(value: 'installments', label: Text(s.t('tk_planSteps'))),
                ],
                selected: {_plan},
                onSelectionChanged: (v) => setState(() => _plan = v.first),
              ),
            ],
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('tk-confirm'),
              onPressed: () {
                final email = _email.text.trim();
                final phone = _phone.text.trim();
                if (_name.text.trim().length < 2) return setState(() => _error = s.t('tk_nameRule'));
                if (email.isEmpty && phone.isEmpty) return setState(() => _error = s.t('tk_contactRule'));
                Navigator.pop(context, {
                  'type_id': widget.type['id'],
                  'full_name': _name.text.trim(),
                  if (email.isNotEmpty) 'email': email,
                  if (phone.isNotEmpty) 'phone': phone,
                  'plan': _plan,
                });
              },
              child: Text(s.t('tk_take')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Invitations personnelles d'un membre (événement réservé aux membres).
class _MyInvites extends StatelessWidget {
  const _MyInvites({required this.eventId, required this.invites, required this.onChange});
  final String eventId;
  final Map<String, dynamic> invites;
  final Future<void> Function() onChange;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = jsonList(invites['items']);
    final quota = asIntOrNull(invites['quota']) ?? 0;
    if (quota <= 0) return const SizedBox.shrink();
    final open = items.where((i) => i['status'] != 'revoked').length;
    return ListGroup(
      title: s.t('tk_invites', {'n': '$open', 'q': '$quota'}),
      children: [
        for (final i in items)
          CompactTile(
            key: Key('tk-inv-${i['id']}'),
            icon: i['guest'] != null ? Icons.how_to_reg : Icons.mail_outline,
            title: '${i['name'] ?? s.t('tk_invite')}',
            subtitle: s.t('tk_inv_${i['status'] ?? 'pending'}'),
            trailing: i['status'] == 'revoked'
                ? null
                : IconButton(
                    tooltip: s.t('tk_revoke'),
                    icon: const Icon(Icons.link_off),
                    onPressed: () async {
                      try {
                        await AppScope.of(context).api.fn('eventInviteRevoke', {'id': i['id']});
                        await onChange();
                      } catch (e) {
                        if (context.mounted) _snack(context, errorText(context, e));
                      }
                    },
                  ),
          ),
        if (open < quota)
          CompactTile(
            key: const Key('tk-inv-new'),
            icon: Icons.person_add_alt,
            title: s.t('tk_newInvite'),
            onTap: () async {
              try {
                final r = jsonMap(await AppScope.of(context).api.fn('eventInviteCreate', {'evenement_id': eventId}));
                final link = '${r['link'] ?? ''}';
                if (link.isNotEmpty) await Clipboard.setData(ClipboardData(text: link));
                if (context.mounted) _snack(context, s.t('tk_inviteCopied'));
                await onChange();
              } catch (e) {
                if (context.mounted) _snack(context, errorText(context, e));
              }
            },
          ),
      ],
    );
  }
}

// ── Billet ──────────────────────────────────────────────────────────────────────────────────

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.ref});
  final String ref;
  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Map<String, dynamic>? _t;
  Map<String, dynamic>? _badge;
  Object? _error;
  Timer? _timer;
  bool _started = false;

  Map<String, dynamic> get _who => _uuid.hasMatch(widget.ref) ? {'id': widget.ref} : {'token': widget.ref};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
      // Badge d'entrée : son code change toutes les 30 s (une capture d'écran ne sert à rien).
      _timer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (appInForeground()) unawaited(_loadBadge());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final t = jsonMap(await AppScope.of(context).api.fn('ticketView', _who));
      if (mounted) setState(() => (_t = t, _error = null));
      await _loadBadge();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadBadge() async {
    try {
      final b = jsonMap(await AppScope.of(context).api.fn('ticketBadge', _who));
      if (mounted) setState(() => _badge = b);
    } catch (_) {}
  }

  Future<void> _pay(bool all) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('ticketPayNext', {..._who, 'all': all}));
      final amount = asIntOrNull(r['due_now_xof']) ?? 0;
      final ctx = '${r['payment_context'] ?? ''}';
      if (!mounted) return;
      if (amount <= 0 || ctx.isEmpty) return _snack(context, s.t('ea_p_nothingDue'));
      final ok = await payWithMobileMoney(
        context,
        amount: amount,
        partnerId: ctx,
        description: s.t('tk_payFor', {'c': '${_t?['code'] ?? ''}'}),
        confirm: (deposit) async {
          await api.fn('ticketConfirmPayment', {..._who, 'transaction_id': deposit});
        },
      );
      if (ok == true) await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = _t;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tk_ticket'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : t == null
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: _content(context, s, t),
                  ),
                ),
              ),
            ),
    );
  }

  List<Widget> _content(BuildContext context, S s, Map<String, dynamic> t) {
    final ev = jsonMap(t['event']);
    final ty = jsonMap(t['type']);
    final status = '${t['status'] ?? 'pending'}';
    final due = asIntOrNull(t['due_today_xof']) ?? 0;
    final total = asIntOrNull(t['total_xof']) ?? 0;
    final paid = asIntOrNull(t['paid_xof']) ?? 0;
    final b = _badge;
    return [
      Text('${ev['titre'] ?? ''}', style: Theme.of(context).textTheme.headlineSmall),
      if (ev['date_debut'] != null) Text(dateTime(context, DateTime.tryParse('${ev['date_debut']}'))),
      if ('${ev['lieu'] ?? ''}'.isNotEmpty) Text('${ev['lieu']}'),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.confirmation_number_outlined),
          title: Text('${t['full_name'] ?? ''} · ${ty['label'] ?? ''}'),
          subtitle: Text('${s.t('tk_code')} ${t['code'] ?? ''} · ${s.t('ea_tk_$status')}'),
        ),
      ),
      if (status == 'cancelled' && t['cancel_reason'] != null) Text('« ${t['cancel_reason']} »'),
      if (status != 'cancelled') ...[
        if (b?['entered'] == true)
          Card(
            key: const Key('tk-badge'),
            color: toneColor(context, Tone.ok),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text(b!['inside'] == true ? s.t('tk_inside') : s.t('tk_outside'), style: Theme.of(context).textTheme.titleMedium),
                if (b['seat'] != null) Text(s.t('ent_seat', {'seat': '${b['seat']}'}), style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 8),
                QrView('${b['payload']}', size: 220),
                Text(s.t('tk_badgeHint'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          )
        else ...[
          Center(child: QrView('${t['code']}', size: 220)),
          Text(s.t('tk_qrHint'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('tk-scan-door'),
            onPressed: () => context.push('/scanner'),
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(s.t('tk_scanDoor')),
          ),
        ],
        const SizedBox(height: 12),
        KpiGrid(items: [
          Kpi(id: 'tk-paid', label: s.t('tk_paid'), value: fcfa(context, paid), icon: Icons.payments_outlined),
          Kpi(id: 'tk-total', label: s.t('tk_total'), value: fcfa(context, total), icon: Icons.receipt_long),
          Kpi(id: 'tk-due', label: s.t('tk_dueToday'), value: fcfa(context, due), icon: Icons.schedule, urgent: due > 0),
        ]),
        if (t['next_due'] != null)
          Text(s.t('tk_nextDue', {
            'x': fcfa(context, asIntOrNull(jsonMap(t['next_due'])['required_xof']) ?? 0),
            'd': dateTime(context, DateTime.tryParse('${jsonMap(t['next_due'])['due_on'] ?? ''}'), time: false),
          })),
        if (paid < total) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('tk-pay'),
            onPressed: () => _pay(false),
            icon: const Icon(Icons.smartphone),
            label: Text(due > 0 ? s.t('tk_payDue', {'x': fcfa(context, due)}) : s.t('tk_payNext')),
          ),
          if (t['plan'] == 'installments')
            TextButton(key: const Key('tk-pay-all'), onPressed: () => _pay(true), child: Text(s.t('tk_payAll'))),
        ],
        if (jsonList(t['payments']).isNotEmpty)
          ListGroup(
            title: s.t('tk_payments'),
            children: [
              for (final p in jsonList(t['payments']))
                CompactTile(
                  icon: Icons.check,
                  title: fcfa(context, asIntOrNull(p['amount_xof']) ?? 0),
                  subtitle: dateTime(context, DateTime.tryParse('${p['created_at'] ?? p['paid_at'] ?? ''}')),
                ),
            ],
          ),
      ],
    ];
  }
}

// ── Mes billets ─────────────────────────────────────────────────────────────────────────────

class MyTicketsScreen extends StatefulWidget {
  const MyTicketsScreen({super.key});
  @override
  State<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends State<MyTicketsScreen> {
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
      final d = jsonMap(await AppScope.of(context).api.fn('myTickets'));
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
      appBar: AppBar(title: Text(s.t('tk_mine'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (items.isEmpty) EmptyState(s.t('tk_none'), icon: Icons.confirmation_number_outlined),
                  AdaptiveCards(children: [
                    for (final t in items)
                      Card(
                        key: Key('tk-mine-${t['id']}'),
                        child: ListTile(
                          leading: const Icon(Icons.confirmation_number_outlined),
                          title: Text('${jsonMap(t['event'])['titre'] ?? ''}'),
                          subtitle: Text([
                            dateTime(context, DateTime.tryParse('${jsonMap(t['event'])['date_debut'] ?? ''}')),
                            s.t('ea_tk_${t['status'] ?? 'pending'}'),
                          ].join(' · ')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/billet/${t['id']}'),
                        ),
                      ),
                  ]),
                ],
              ),
            ),
    );
  }
}

// ── Entrée par le QR de la porte ────────────────────────────────────────────────────────────

class EntrySelfScreen extends StatefulWidget {
  const EntrySelfScreen({super.key, required this.eventId, required this.k});
  final String eventId;
  final String k;
  @override
  State<EntrySelfScreen> createState() => _EntrySelfScreenState();
}

class _EntrySelfScreenState extends State<EntrySelfScreen> {
  Map<String, dynamic>? _r;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final r = jsonMap(await AppScope.of(context).api.fn('entrySelf', {'event_id': widget.eventId, 'k': widget.k}));
          if (mounted) setState(() => _r = r);
        } catch (e) {
          if (mounted) setState(() => _r = {'ok': false, 'message': errorText(context, e)});
        }
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = _r;
    final ok = r?['ok'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tk_entry'))),
      body: r == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(ok ? Icons.check_circle : Icons.block, size: 72, color: ok ? Status.success(context) : Status.danger(context)),
                  const SizedBox(height: 12),
                  Text(
                    ok
                        ? s.t('tk_entryOk', {'n': '${r['full_name'] ?? ''}'})
                        : '${r['message'] ?? s.t('tk_entry_${r['reason'] ?? 'refused'}')}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (r['seat'] != null) Text(s.t('ent_seat', {'seat': '${r['seat']}'}), style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 16),
                  if (r['ticket_id'] != null)
                    FilledButton(onPressed: () => context.push('/billet/${r['ticket_id']}'), child: Text(s.t('tk_openTicket')))
                  else if (r['login'] == true)
                    FilledButton(onPressed: () => context.push('/connexion'), child: Text(s.t('tk_signInBtn')))
                  else
                    FilledButton(onPressed: () => context.push('/mes-billets'), child: Text(s.t('tk_mine'))),
                ]),
              ),
            ),
    );
  }
}

// ── Invitation reçue ────────────────────────────────────────────────────────────────────────

class EventInviteScreen extends StatefulWidget {
  const EventInviteScreen({super.key, required this.token});
  final String token;
  @override
  State<EventInviteScreen> createState() => _EventInviteScreenState();
}

class _EventInviteScreenState extends State<EventInviteScreen> {
  Map<String, dynamic>? _r;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_accept());
    }
  }

  Future<void> _accept() async {
    final scope = AppScope.of(context);
    if (!scope.auth.signedIn) return;
    setState(() => _error = null);
    try {
      final r = jsonMap(await scope.api.fn('eventInviteAccept', {'token': widget.token}));
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final signedIn = AppScope.of(context).auth.signedIn;
    final r = _r;
    Widget body;
    if (!signedIn) {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        Text(s.t('tk_inviteSignIn'), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => context.push('/connexion'), child: Text(s.t('tk_signInBtn'))),
      ]);
    } else if (_error != null) {
      body = ErrorState(_error!, onRetry: _accept);
    } else if (r == null) {
      body = const CircularProgressIndicator();
    } else if (r['need_complete'] == true) {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        Text(s.t('tk_membersComplete'), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => context.push('/compte'), child: Text(s.t('tk_completeAccount'))),
      ]);
    } else {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.celebration_outlined, size: 56),
        const SizedBox(height: 8),
        Text(s.t('tk_inviteOk', {'t': '${r['titre'] ?? ''}'}), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => context.push('/fiche/evenements/${r['evenement_id']}'),
          child: Text(s.t('tk_seeEvent')),
        ),
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tk_inviteTitle'))),
      body: Center(child: Padding(padding: const EdgeInsets.all(24), child: body)),
    );
  }
}
