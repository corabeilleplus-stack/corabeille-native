// Relation client dans l'application (propriétaire, 09/12/2026 : espace équipe natif).
// Mêmes fonctions et mêmes règles que /admin/crm du site : contactsSearch (recherche, vues
// Tous / Prospects / Relances, étapes), contactGet, contactSave (nouvelle fiche, étape, prochaine
// action, accord de relance daté par le serveur), contactHistory (commandes, formations,
// messages, journal) et contactLogContact (relance notée, seulement avec l'accord de la personne
// pour ce canal). Lecture : admin, commercial, marketing (le marketing ne reçoit ni téléphone ni
// notes) ; modification : admin et commercial. Le serveur refait chaque contrôle. L'effacement
// à la demande de la personne (irréversible) reste sur le site, réservé à l'administration.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/phone_call.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/remote.dart';
import '../core/json.dart';
import '../ui/dashboard.dart';
import '../ui/sectioned_list.dart';

const kCrmRoles = {'admin', 'commercial_manager', 'marketing_manager'};
const kCrmStages = ['discovery', 'interest', 'negotiation', 'client', 'loyal'];
const kProspectStatuses = ['nouveau', 'contacte', 'inscrit', 'forme', 'perdu'];
const kConsentStatuses = ['unknown', 'given', 'refused', 'withdrawn'];
const kConsentChannels = ['email', 'whatsapp', 'sms', 'phone'];


/// Relance permise seulement avec l'accord de la personne pour ce canal (même règle que le site).
bool canContact(Map<String, dynamic> c, String channel) =>
    c['consent_status'] == 'given' &&
    (c['consent_channels'] as List? ?? const []).contains(channel);

String _stageLabel(S s, dynamic v) {
  final k = kCrmStages.contains(v) ? v : 'discovery';
  return s.t('crm_st_$k');
}

class CrmScreen extends StatefulWidget {
  const CrmScreen({super.key, this.startNew = false});

  /// Ouvre directement « Nouveau contact » (action rapide de l'accueil), si le rôle peut écrire.
  final bool startNew;
  @override
  State<CrmScreen> createState() => _CrmScreenState();
}

class _CrmScreenState extends State<CrmScreen> {
  final _q = TextEditingController();
  final _items = <Map<String, dynamic>>[];
  Map<String, dynamic> _stages = const {};
  String _view = 'all';
  String? _stageFilter;
  int _page = 0;
  int _total = 0;
  bool _more = false;
  bool _canWrite = false;
  bool _openedNew = false;
  bool _loading = false;
  Object? _error;
  bool _started = false;
  Timer? _debounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load(reset: true));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final page = reset ? 0 : _page + 1;
    try {
      final d = jsonMap(
        await AppScope.of(context).api.fn('contactsSearch', {
          if (_q.text.trim().length >= 2) 'q': _q.text.trim(),
          if (_stageFilter != null) 'stage': _stageFilter,
          'view': _view,
          'page': page,
        }),
      );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(jsonList(d['items']));
        _page = page;
        _total = (d['total'] as num?)?.toInt() ?? _items.length;
        _more = d['has_more'] == true;
        _stages = jsonMap(d['stages']);
        _canWrite = d['can_write'] == true;
      });
      if (reset && widget.startNew && !_openedNew && _canWrite) {
        _openedNew = true;
        unawaited(_new());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _new() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _NewContactSheet(),
    );
    if (v == null || !mounted) return;
    try {
      final r = jsonMap(
        await AppScope.of(context).api.fn('contactSave', {'values': v}),
      );
      if (!mounted) return;
      final dup = r['duplicate_id'];
      if (dup != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.t('crm_duplicate')),
            action: SnackBarAction(
              label: s.t('crm_open'),
              onPressed: () => context.push('/equipe/clients/$dup'),
            ),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('crm_saved'))));
      await _load(reset: true);
      if (mounted && r['id'] != null) {
        unawaited(context.push('/equipe/clients/${r['id']}'));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('crm_title'))),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              key: const Key('crm-new'),
              onPressed: _new,
              icon: const Icon(Icons.person_add_alt),
              label: Text(s.t('crm_new')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
          children: [
            TextField(
              key: const Key('crm-q'),
              controller: _q,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: s.t('crm_search'),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(
                  const Duration(milliseconds: 400),
                  () => _load(reset: true),
                );
              },
              onSubmitted: (_) => _load(reset: true),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final v in const ['all', 'prospects', 'relances'])
                  ChoiceChip(
                    key: Key('crm-view-$v'),
                    label: Text(s.t('crm_v_$v')),
                    selected: _view == v,
                    onSelected: (_) {
                      setState(() => _view = v);
                      unawaited(_load(reset: true));
                    },
                  ),
              ],
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final st in kCrmStages)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text('${_stageLabel(s, st)} (${_stages[st] ?? 0})'),
                        selected: _stageFilter == st,
                        onSelected: (v) {
                          setState(() => _stageFilter = v ? st : null);
                          unawaited(_load(reset: true));
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  s.t('crm_count', {'n': '$_total'}),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (_error != null)
              ErrorState(_error!, onRetry: () => _load(reset: true)),
            if (_error == null && !_loading && _items.isEmpty)
              EmptyState(s.t('crm_empty'), icon: Icons.groups_outlined),
            AdaptiveListGroup(children: [for (final c in _items)
              ListTile(
                  key: Key('crm-${c['id']}'),
                  leading: CircleAvatar(
                    backgroundColor: Brand.gold.withValues(alpha: 0.2),
                    child: Text(
                      '${c['full_name'] ?? '?'}'.trim().isEmpty
                          ? '?'
                          : '${c['full_name']}'.trim()[0].toUpperCase(),
                    ),
                  ),
                  title: Text('${c['full_name'] ?? ''}'),
                  subtitle: Text(
                    [
                      _stageLabel(s, c['stage']),
                      if (kProspectStatuses.contains(c['prospect_status']))
                        s.t('crm_ps_${c['prospect_status']}'),
                      if (c['next_action_at'] != null)
                        s.t('crm_nextAt', {
                          'at': dateTime(
                            context,
                            DateTime.tryParse('${c['next_action_at']}'),
                          ),
                        }),
                      '${c['email'] ?? ''}',
                    ].where((x) => x.isNotEmpty).join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await context.push('/equipe/clients/${c['id']}');
                    unawaited(_load(reset: true));
                  },
                )]),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!_loading && _more)
              OutlinedButton(
                onPressed: () => _load(),
                child: Text(s.t('n_more')),
              ),
          ],
        ),
      ),
    );
  }
}

class _NewContactSheet extends StatefulWidget {
  const _NewContactSheet();
  @override
  State<_NewContactSheet> createState() => _NewContactSheetState();
}

class _NewContactSheetState extends State<_NewContactSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _place = TextEditingController();
  final _notes = TextEditingController();
  String _stage = 'discovery';
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _place, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.t('crm_new'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            TextField(
              key: const Key('crm-f-name'),
              controller: _name,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.t('crm_name')),
            ),
            TextField(
              key: const Key('crm-f-email'),
              controller: _email,
              maxLength: 320,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: s.t('crm_email')),
            ),
            TextField(
              controller: _phone,
              maxLength: 100,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: s.t('crm_phone')),
            ),
            TextField(
              controller: _place,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.t('crm_place')),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _stage,
              decoration: InputDecoration(labelText: s.t('crm_stage')),
              items: [
                for (final st in kCrmStages)
                  DropdownMenuItem(value: st, child: Text(_stageLabel(s, st))),
              ],
              onChanged: (v) => setState(() => _stage = v ?? 'discovery'),
            ),
            TextField(
              controller: _notes,
              maxLines: 3,
              maxLength: 2000,
              decoration: InputDecoration(labelText: s.t('crm_notes')),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              key: const Key('crm-f-save'),
              onPressed: () {
                final email = _email.text.trim().toLowerCase();
                if (_name.text.trim().isEmpty ||
                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  setState(() => _error = s.t('crm_rule'));
                  return;
                }
                Navigator.pop(context, {
                  'full_name': _name.text.trim(),
                  'email': email,
                  if (_phone.text.trim().isNotEmpty)
                    'phone': _phone.text.trim(),
                  if (_place.text.trim().isNotEmpty)
                    'location': _place.text.trim(),
                  'stage': _stage,
                  if (_notes.text.trim().isNotEmpty)
                    'notes': _notes.text.trim(),
                });
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

class CrmContactScreen extends StatefulWidget {
  const CrmContactScreen({super.key, required this.id});
  final String id;
  @override
  State<CrmContactScreen> createState() => _CrmContactScreenState();
}

class _CrmContactScreenState extends State<CrmContactScreen> {
  Map<String, dynamic>? _c;
  Map<String, dynamic>? _history;
  Object? _error;
  bool _started = false;

  /// Modification permise : l'historique n'est servi qu'à l'administration et au commercial.
  bool get _canWrite => _history != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  /// Effacement à la demande de la personne : administration seulement, confirmation écrite.
  bool _admin = false;

  Future<void> _erase() async {
    final s = S.of(context);
    final v = await askSheet(
      context,
      title: s.t('cer_button'),
      intro: s.t('cer_text'),
      confirm: s.t('cer_button'),
      danger: true,
      fields: [AskField('word', s.t('cer_word'), max: 20)],
    );
    if (v == null || !mounted) return;
    if (v['word'] != 'EFFACER') return _say(s.t('cer_wrong'));
    final ok = await runAction(context, (api) => api.fn('contactErase', {'id': widget.id, 'confirm': 'EFFACER'}), done: s.t('cer_done'));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    if (!_admin) {
      try {
        _admin = (await api.me()).isAdmin;
      } catch (_) {}
    }
    try {
      final c = jsonMap(await api.fn('contactGet', {'id': widget.id}));
      Map<String, dynamic>? h;
      try {
        h = jsonMap(await api.fn('contactHistory', {'id': widget.id}));
      } catch (_) {}
      if (mounted) {
        setState(() {
          _c = c;
          _history = h;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _save(Map<String, dynamic> values) async {
    final s = S.of(context);
    try {
      final r = jsonMap(
        await AppScope.of(
          context,
        ).api.fn('contactSave', {'id': widget.id, 'values': values}),
      );
      if (!mounted) return;
      if (r['id'] != null) setState(() => _c = {..._c ?? {}, ...r});
      _say(s.t('crm_saved'));
      unawaited(_load());
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Future<void> _relance(String channel) async {
    final c = _c!;
    final Uri uri;
    if (channel == 'whatsapp') {
      final digits = '${c['phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.isEmpty) return;
      uri = Uri.parse('https://wa.me/$digits');
    } else {
      uri = Uri(scheme: 'mailto', path: '${c['email']}');
    }
    try {
      await AppScope.of(
        context,
      ).api.fn('contactLogContact', {'id': widget.id, 'channel': channel});
    } catch (e) {
      if (mounted) _say(errorText(context, e));
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    unawaited(_load());
  }

  Future<void> _nextAction() async {
    final v = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          _NextActionDialog(note: '${_c?['next_action_note'] ?? ''}'),
    );
    if (v != null) await _save(v);
  }

  Future<void> _consent() async {
    final v = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ConsentDialog(
        status: '${_c?['consent_status'] ?? 'unknown'}',
        channels: [
          for (final x in (_c?['consent_channels'] as List? ?? const [])) '$x',
        ],
      ),
    );
    if (v != null) await _save(v);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = _c;
    return Scaffold(
      appBar: AppBar(
        title: Text(c == null ? s.t('crm_title') : '${c['full_name'] ?? ''}'),
      ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : c == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body(context, c)),
    );
  }

  Widget _body(BuildContext context, Map<String, dynamic> c) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final phone = '${c['phone'] ?? ''}';
    final h = _history;
    return SectionedList(
      splitOnTitles: true,
      children: [
        Text('${c['full_name'] ?? ''}', style: t.titleLarge),
        SelectableText('${c['email'] ?? ''}'),
        if (phone.isNotEmpty) SelectableText(phone),
        if ('${c['location'] ?? ''}'.isNotEmpty) Text('${c['location']}'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (phone.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => callNumber(context, phone),
                icon: const Icon(Icons.phone),
                label: Text(s.t('fld_call')),
              ),
            if (_canWrite && phone.isNotEmpty && canContact(c, 'whatsapp'))
              OutlinedButton.icon(
                key: const Key('crm-wa'),
                onPressed: () => _relance('whatsapp'),
                icon: const Icon(Icons.chat),
                label: const Text('WhatsApp'),
              ),
            if (_canWrite && canContact(c, 'email'))
              OutlinedButton.icon(
                key: const Key('crm-mail'),
                onPressed: () => _relance('email'),
                icon: const Icon(Icons.mail_outline),
                label: Text(s.t('crm_ch_email')),
              ),
            if (_admin)
              ActionButton(
                key: const Key('crm-erase'),
                label: s.t('cer_button'),
                icon: Icons.delete_forever_outlined,
                style: ActionStyle.text,
                onPressed: _erase,
              ),
          ],
        ),
        if (_canWrite && !canContact(c, 'whatsapp') && !canContact(c, 'email'))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(s.t('crm_noConsent'), style: t.bodySmall),
          ),
        const Divider(height: 28),
        if (_canWrite)
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('crm-stage'),
            initialValue: kCrmStages.contains(c['stage'])
                ? '${c['stage']}'
                : 'discovery',
            decoration: InputDecoration(labelText: s.t('crm_stage')),
            items: [
              for (final st in kCrmStages)
                DropdownMenuItem(value: st, child: Text(_stageLabel(s, st))),
            ],
            onChanged: (v) {
              if (v != null && v != c['stage']) unawaited(_save({'stage': v}));
            },
          )
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('crm_stage')),
            subtitle: Text(_stageLabel(s, c['stage'])),
          ),
        if (c['prospect_status'] != null || _canWrite)
          _canWrite
              ? DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: kProspectStatuses.contains(c['prospect_status'])
                      ? '${c['prospect_status']}'
                      : null,
                  decoration: InputDecoration(labelText: s.t('crm_prospect')),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(s.t('crm_notProspect')),
                    ),
                    for (final p in kProspectStatuses)
                      DropdownMenuItem<String?>(
                        value: p,
                        child: Text(s.t('crm_ps_$p')),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != c['prospect_status']) {
                      unawaited(_save({'prospect_status': v}));
                    }
                  },
                )
              : ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('crm_prospect')),
                  subtitle: Text(s.t('crm_ps_${c['prospect_status']}')),
                ),
        ListTile(
          key: const Key('crm-next'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_note),
          title: Text(s.t('crm_next')),
          subtitle: Text(
            c['next_action_at'] == null
                ? s.t('crm_none')
                : [
                    dateTime(
                      context,
                      DateTime.tryParse('${c['next_action_at']}'),
                    ),
                    if ('${c['next_action_note'] ?? ''}'.isNotEmpty)
                      '${c['next_action_note']}',
                  ].join(' · '),
          ),
          trailing: _canWrite ? const Icon(Icons.edit) : null,
          onTap: _canWrite ? _nextAction : null,
        ),
        ListTile(
          key: const Key('crm-consent'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.verified_user_outlined),
          title: Text(s.t('crm_consent')),
          subtitle: Text(
            [
              s.t(
                'crm_cs_${kConsentStatuses.contains(c['consent_status']) ? c['consent_status'] : 'unknown'}',
              ),
              for (final ch in (c['consent_channels'] as List? ?? const []))
                if (kConsentChannels.contains(ch)) s.t('crm_ch_$ch'),
            ].join(' · '),
          ),
          trailing: _canWrite ? const Icon(Icons.edit) : null,
          onTap: _canWrite ? _consent : null,
        ),
        if ('${c['notes'] ?? ''}'.isNotEmpty) ...[
          Text(s.t('crm_notes'), style: t.titleSmall),
          SelectableText('${c['notes']}'),
        ],
        if (h != null) ...[
          const Divider(height: 28),
          Text(s.t('crm_history'), style: t.titleMedium),
          for (final o in jsonList(h['orders']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(
                '${o['order_number'] ?? ''} · ${fcfa(context, (o['total_xof'] as num?)?.toInt())}',
              ),
              subtitle: Text(
                dateTime(
                  context,
                  DateTime.tryParse('${o['created_at'] ?? ''}'),
                ),
              ),
              onTap: o['order_number'] == null
                  ? null
                  : () => context.push(
                      Uri(
                        path: '/equipe/commandes',
                        queryParameters: {'q': '${o['order_number']}'},
                      ).toString(),
                    ),
            ),
          for (final r in jsonList(h['registrations']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: Text('${r['formation'] ?? s.t('crm_formation')}'),
              subtitle: Text(
                '${fcfa(context, (r['paid_xof'] as num?)?.toInt())} / ${fcfa(context, (r['total_xof'] as num?)?.toInt())} · ${dateTime(context, DateTime.tryParse('${r['created_at'] ?? ''}'))}',
              ),
            ),
          for (final m in jsonList(h['messages']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.mail_outline),
              title: Text('${m['subject'] ?? ''}'),
              subtitle: Text(
                dateTime(
                  context,
                  DateTime.tryParse('${m['created_at'] ?? ''}'),
                ),
              ),
            ),
          if (jsonList(h['orders']).isEmpty &&
              jsonList(h['registrations']).isEmpty &&
              jsonList(h['messages']).isEmpty)
            Text(s.t('crm_noHistory'), style: t.bodySmall),
          const SizedBox(height: 8),
          Text(s.t('crm_journal'), style: t.titleSmall),
          for (final e in jsonList(h['events']))
            Text(
              '${dateTime(context, DateTime.tryParse('${e['created_at'] ?? ''}'))} · ${s.has('crm_ev_${e['kind']}') ? s.t('crm_ev_${e['kind']}') : e['kind']}',
              style: t.bodySmall,
            ),
        ],
      ],
    );
  }
}

class _NextActionDialog extends StatefulWidget {
  const _NextActionDialog({required this.note});
  final String note;
  @override
  State<_NextActionDialog> createState() => _NextActionDialogState();
}

class _NextActionDialogState extends State<_NextActionDialog> {
  late final _note = TextEditingController(text: widget.note);
  DateTime? _at;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      initialDate: now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (t == null) return;
    setState(() => _at = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('crm_next')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(
              _at == null ? s.t('crm_pickDate') : dateTime(context, _at),
            ),
            onTap: _pick,
          ),
          TextField(
            key: const Key('crm-next-note'),
            controller: _note,
            maxLength: 500,
            decoration: InputDecoration(labelText: s.t('crm_nextNote')),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, {
            'next_action_at': null,
            'next_action_note': '',
          }),
          child: Text(s.t('crm_clear')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('crm-next-ok'),
          onPressed: _at == null
              ? null
              : () => Navigator.pop(context, {
                  'next_action_at': _at!.toUtc().toIso8601String(),
                  'next_action_note': _note.text.trim(),
                }),
          child: Text(s.t('save')),
        ),
      ],
    );
  }
}

class _ConsentDialog extends StatefulWidget {
  const _ConsentDialog({required this.status, required this.channels});
  final String status;
  final List<String> channels;
  @override
  State<_ConsentDialog> createState() => _ConsentDialogState();
}

class _ConsentDialogState extends State<_ConsentDialog> {
  late String _status = kConsentStatuses.contains(widget.status)
      ? widget.status
      : 'unknown';
  late final Set<String> _channels = {...widget.channels};

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('crm_consent')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t('crm_consentHint'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            RadioGroup<String>(
              groupValue: _status,
              onChanged: (v) => setState(() => _status = v ?? 'unknown'),
              child: Column(
                children: [
                  for (final st in kConsentStatuses)
                    RadioListTile<String>(
                      key: Key('crm-cs-$st'),
                      contentPadding: EdgeInsets.zero,
                      value: st,
                      title: Text(s.t('crm_cs_$st')),
                    ),
                ],
              ),
            ),
            if (_status == 'given')
              for (final ch in kConsentChannels)
                CheckboxListTile(
                  key: Key('crm-ch-$ch'),
                  contentPadding: EdgeInsets.zero,
                  value: _channels.contains(ch),
                  title: Text(s.t('crm_ch_$ch')),
                  onChanged: (v) => setState(
                    () => v == true ? _channels.add(ch) : _channels.remove(ch),
                  ),
                ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('crm-consent-ok'),
          onPressed: () => Navigator.pop(context, {
            'consent_status': _status,
            'consent_channels': _status == 'given'
                ? [
                    for (final ch in kConsentChannels)
                      if (_channels.contains(ch)) ch,
                  ]
                : <String>[],
          }),
          child: Text(s.t('save')),
        ),
      ],
    );
  }
}
