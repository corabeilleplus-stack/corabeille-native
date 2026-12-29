// Centre d'échanges (parité du 28/12/2026) : même centre que le site (/admin/api, ExchangeHub,
// ExchangeRules). Raccordements (rucher connecté, étiqueteuse, machine, logiciel, plateforme), un
// secret par appareil montré une seule fois à l'administration (jamais gardé ni journalisé par
// l'application), révocation, envoi vers un logiciel, journal, événements créés, règles
// « quand … alors … ». Administration seule (vérifiée par la base). Rien n'est pré-rempli.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

const kExchangeRoles = {'admin'};
const kXcKinds = ['hive_sensor', 'labeler', 'machine', 'software', 'platform'];
const _ruleRoles = ['admin', 'field_technician', 'operations_manager', 'shop_manager', 'commercial_manager', 'academic_manager', 'marketing_manager'];
const _ops = {'gt': '>', 'gte': '≥', 'lt': '<', 'lte': '≤', 'eq': '=', 'ne': '≠'};

String xcErr(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('xc_err_${e.message}')) return s.t('xc_err_${e.message}');
  if (e is ApiError && e.message != null && RegExp(r'^[a-z_]+$').hasMatch(e.message!)) return s.t('xc_err_failed');
  return errorText(context, e);
}

class StaffExchangesScreen extends StatefulWidget {
  const StaffExchangesScreen({super.key});
  @override
  State<StaffExchangesScreen> createState() => _StaffExchangesScreenState();
}

class _StaffExchangesScreenState extends State<StaffExchangesScreen> {
  Map<String, dynamic>? _d, _rules;
  Object? _error;
  String _tab = 'links';
  String? _open;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('exchangesBoard', {}));
      Map<String, dynamic>? rules;
      try {
        rules = jsonMap(await api.fn('exchangeRulesBoard', {}));
      } catch (_) {}
      if (mounted) setState(() => (_d = r, _rules = rules, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<Map<String, dynamic>?> _act(String fn, Map<String, dynamic> body, [String? done]) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = await AppScope.of(context).api.fn(fn, body);
      if (!mounted) return null;
      if (done != null) _snack(s.t(done));
      await _load();
      return r is Map ? jsonMap(r) : <String, dynamic>{};
    } catch (e) {
      if (mounted) _snack(xcErr(context, e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Secret montré une seule fois : copié par l'administration, puis oublié par l'écran.
  Future<void> _showSecret(String linkId, Map<String, dynamic> r) async {
    final s = S.of(context);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text(s.t('xc_secretTitle')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${s.t('xc_linkId')} $linkId', style: Theme.of(c).textTheme.bodySmall),
          const SizedBox(height: 8),
          SelectableText('${r['secret']}', key: const Key('xc-secret'), style: const TextStyle(fontFamily: 'monospace')),
          TextButton.icon(
            icon: const Icon(Icons.copy),
            onPressed: () => Clipboard.setData(ClipboardData(text: '${r['secret']}')),
            label: Text(s.t('xc_copy')),
          ),
        ]),
        actions: [FilledButton(key: const Key('xc-secret-done'), onPressed: () => Navigator.pop(c), child: Text(s.t('xc_copied')))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(xcErr(context, _error!))));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d['ready'] != true) {
      body = Center(child: EmptyState(s.t('xc_notReady')));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('xc_intro'), style: Theme.of(context).textTheme.bodySmall),
          if (d['key_ready'] != true) Card(child: ListTile(leading: const Icon(Icons.key_off_outlined), title: Text(s.t('xc_keyMissing')))),
          Wrap(spacing: 6, children: [
            for (final t in ['links', 'events', 'rules', 'protocol'])
              ChoiceChip(key: Key('xc-tab-$t'), label: Text(s.t('xc_tab_$t')), selected: _tab == t, onSelected: (_) => setState(() => _tab = t)),
          ]),
          const SizedBox(height: 8),
          ...switch (_tab) {
            'events' => _events(d),
            'rules' => _rulesView(d),
            'protocol' => [_protocol()],
            _ => _links(d),
          },
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('xc_title'))), body: body);
  }

  List<Widget> _links(Map<String, dynamic> d) {
    final s = S.of(context);
    final links = jsonList(d['links']);
    final eventTypes = jsonList(d['event_types']);
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          key: const Key('xc-new'),
          icon: const Icon(Icons.add_link),
          onPressed: () async {
            final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => ExchangeLinkFormScreen(apiaries: jsonList(d['apiaries']))));
            if (v != null) await _act('exchangeSave', v, 'xc_created');
          },
          label: Text(s.t('xc_newLink')),
        ),
      ),
      if (links.isEmpty) EmptyState(s.t('xc_noLinks')),
      for (final l in links)
        Card(
          key: Key('xc-l-${l['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text('${l['name']} · ${s.t('xc_kind_${l['kind']}')}${l['apiary_name'] != null ? ' · ${l['apiary_name']}' : ''}',
                      style: Theme.of(context).textTheme.titleSmall),
                ),
                Chip(label: Text(s.t('xc_st_${l['status']}'))),
              ]),
              if ((asIntOrNull(l['out_pending']) ?? 0) > 0 || (asIntOrNull(l['out_failed']) ?? 0) > 0)
                Text(s.t('xc_outPending', {'p': '${l['out_pending'] ?? 0}', 'f': '${l['out_failed'] ?? 0}'}), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              Text(
                [
                  '${s.t('xc_linkId')} ${l['id']}',
                  if (l['secret_hint'] != null) 'secret ${l['secret_hint']}… (v${l['secret_version']})',
                  s.t('xc_today', {'n': '${l['today_in'] ?? 0}', 'max': '${l['daily_limit'] ?? '—'}'}),
                  s.t('xc_lastSeen', {'date': l['last_seen_at'] == null ? '—' : dateTime(context, DateTime.tryParse('${l['last_seen_at']}')?.toLocal())}),
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Wrap(spacing: 8, children: [
                if (l['status'] != 'revoked') ...[
                  OutlinedButton(
                    key: Key('xc-secret-${l['id']}'),
                    onPressed: _busy || d['key_ready'] != true
                        ? null
                        : () async {
                            final r = await _act('exchangeNewSecret', {'id': l['id']});
                            if (r != null && r['secret'] != null && mounted) await _showSecret('${l['id']}', r);
                          },
                    child: Text(s.t(l['status'] == 'pending' ? 'xc_genSecret' : 'xc_renewSecret')),
                  ),
                  TextButton(
                    key: Key('xc-revoke-${l['id']}'),
                    onPressed: _busy
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                content: Text(s.t('xc_revokeConfirm', {'name': '${l['name']}'})),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('fw_back'))),
                                  FilledButton(key: const Key('xc-revoke-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('xc_revoke'))),
                                ],
                              ),
                            );
                            if (ok == true) await _act('exchangeRevoke', {'id': l['id']}, 'xc_revoked');
                          },
                    child: Text(s.t('xc_revoke')),
                  ),
                ],
                TextButton(
                  key: Key('xc-open-${l['id']}'),
                  onPressed: () => setState(() => _open = _open == l['id'] ? null : '${l['id']}'),
                  child: Text(s.t('xc_sendAndJournal')),
                ),
              ]),
              if (_open == l['id']) ...[
                if (l['status'] == 'active') _OutboundForm(key: ValueKey('out-${l['id']}'), link: l, eventTypes: eventTypes, run: _act),
                _Journal(linkId: '${l['id']}'),
              ],
            ]),
          ),
        ),
      if (links.isNotEmpty)
        OutlinedButton(key: const Key('xc-send-now'), onPressed: _busy ? null : () => _act('exchangeSendNow', {}, 'xc_sentNow'), child: Text(s.t('xc_sendNow'))),
    ];
  }

  List<Widget> _events(Map<String, dynamic> d) {
    final s = S.of(context);
    final custom = jsonList(d['event_types']).where((t) => t['builtin'] != true).toList();
    return [
      Text(s.t('xc_eventsHelp'), style: Theme.of(context).textTheme.bodySmall),
      for (final t in custom) ListTile(dense: true, title: Text('${t['label']}'), subtitle: Text('${t['key']}')),
      _EventTypeForm(run: _act),
    ];
  }

  List<Widget> _rulesView(Map<String, dynamic> d) {
    final s = S.of(context);
    final rb = _rules;
    if (rb == null || rb['ready'] != true) return [Text(s.t('xc_rulesNotReady'))];
    final links = jsonList(d['links']);
    final rules = jsonList(rb['rules']);
    final staff = jsonList(rb['staff']);
    final custom = jsonList(d['event_types']).where((t) => t['builtin'] != true).toList();
    Future<void> edit([Map<String, dynamic>? r]) async {
      final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
        builder: (_) => ExchangeRuleFormScreen(rule: r, links: links, staff: staff, events: custom),
      ));
      if (v != null) await _act('exchangeSaveRule', v, v['active'] == true ? 'xc_ruleSavedOn' : 'xc_ruleSavedOff');
    }

    return [
      Text(s.t('xc_rulesIntro'), style: Theme.of(context).textTheme.bodySmall),
      Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(key: const Key('xc-rule-new'), icon: const Icon(Icons.add), onPressed: edit, label: Text(s.t('xc_ruleNew')))),
      if (rules.isEmpty) Text(s.t('xc_noRules')),
      for (final r in rules)
        Card(
          key: Key('xc-r-${r['id']}'),
          child: ListTile(
            title: Text('${r['name']}'),
            subtitle: Text([
              s.t(r['active'] == true ? 'xc_on' : 'xc_off'),
              s.t('xc_fires', {'n': '${r['fires_7d'] ?? 0}'}),
            ].join(' · ')),
            onTap: () => edit(r),
            trailing: IconButton(
              key: Key('xc-r-toggle-${r['id']}'),
              tooltip: s.t(r['active'] == true ? 'xc_turnOff' : 'xc_turnOn'),
              icon: Icon(r['active'] == true ? Icons.toggle_on : Icons.toggle_off_outlined),
              onPressed: _busy ? null : () => _act('exchangeSaveRule', exchangeRulePayload({...r, 'active': r['active'] != true}), r['active'] == true ? 'xc_ruleOff' : 'xc_ruleOn'),
            ),
          ),
        ),
      if (jsonList(rb['fires']).isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(s.t('xc_lastFires')),
          children: [
            for (final x in jsonList(rb['fires']))
              ListTile(dense: true, title: Text('${x['rule']} · ${x['link']}'), subtitle: Text(dateTime(context, DateTime.tryParse('${x['fired_at']}')?.toLocal()))),
          ],
        ),
    ];
  }

  Widget _protocol() {
    final s = S.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.t('xc_protocolTitle'), style: Theme.of(context).textTheme.titleSmall),
          Text(s.t('xc_protocol1')),
          const SelectableText('X-CB-Link\nX-CB-Timestamp\nX-CB-Signature = hex(HMAC-SHA256(secret, timestamp + "." + corps))', style: TextStyle(fontFamily: 'monospace')),
          Text(s.t('xc_protocol2')),
          Text(s.t('xc_protocol3')),
        ]),
      ),
    );
  }
}

class _OutboundForm extends StatefulWidget {
  const _OutboundForm({super.key, required this.link, required this.eventTypes, required this.run});
  final Map<String, dynamic> link;
  final List<Map<String, dynamic>> eventTypes;
  final Future<Map<String, dynamic>?> Function(String, Map<String, dynamic>, [String?]) run;
  @override
  State<_OutboundForm> createState() => _OutboundFormState();
}

class _OutboundFormState extends State<_OutboundForm> {
  late final _url = TextEditingController(text: '${widget.link['outbound_url'] ?? ''}');
  late final Set<String> _events = {for (final e in (widget.link['outbound_events'] as List? ?? const [])) '$e'};
  late bool _personal = widget.link['share_personal'] == true;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final url = _url.text.trim();
    final urlOk = url.isEmpty || url.startsWith('https://');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(),
      Text(s.t('xc_outTitle'), style: Theme.of(context).textTheme.titleSmall),
      TextField(
        key: Key('xc-url-${widget.link['id']}'),
        controller: _url,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(labelText: s.t('xc_outUrl'), hintText: 'https://…', errorText: urlOk ? null : s.t('xc_err_url_invalid')),
        onChanged: (_) => setState(() {}),
      ),
      Wrap(spacing: 6, children: [
        for (final t in widget.eventTypes)
          FilterChip(
            label: Text('${t['label']}'),
            selected: _events.contains('${t['key']}'),
            onSelected: (v) => setState(() => v ? _events.add('${t['key']}') : _events.remove('${t['key']}')),
          ),
      ]),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _personal,
        title: Text(s.t('xc_personal')),
        onChanged: (v) => setState(() => _personal = v == true),
      ),
      Wrap(spacing: 8, children: [
        FilledButton(
          key: Key('xc-out-save-${widget.link['id']}'),
          onPressed: !urlOk
              ? null
              : () => widget.run('exchangeSetOutbound', {'id': widget.link['id'], 'url': url.isEmpty ? null : url, 'events': _events.toList(), 'share_personal': _personal}, 'xc_outSaved'),
          child: Text(s.t('xc_outSave')),
        ),
        OutlinedButton(
          onPressed: widget.link['outbound_url'] == null ? null : () => widget.run('exchangeTest', {'id': widget.link['id']}, 'xc_testDone'),
          child: Text(s.t('xc_test')),
        ),
      ]),
    ]);
  }
}

class _Journal extends StatefulWidget {
  const _Journal({required this.linkId});
  final String linkId;
  @override
  State<_Journal> createState() => _JournalState();
}

class _JournalState extends State<_Journal> {
  List<Map<String, dynamic>>? _rows;
  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(() async {
      if (!mounted) return;
      final api = AppScope.of(context).api;
      try {
        final r = await api.fn('exchangesJournal', {'link_id': widget.linkId, 'direction': null});
        if (mounted) setState(() => _rows = r is List ? jsonList(r) : const []);
      } catch (_) {
        if (mounted) setState(() => _rows = const []);
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = _rows;
    if (rows == null) return const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator());
    if (rows.isEmpty) return Text(s.t('xc_noMessages'), style: Theme.of(context).textTheme.bodySmall);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.t('xc_journal'), style: Theme.of(context).textTheme.titleSmall),
      for (final m in rows)
        ListTile(
          dense: true,
          title: Text('${m['direction'] == 'out' ? '→' : '←'} ${m['status'] ?? ''} · ${m['type'] ?? ''} · ${m['event_id'] ?? ''}'),
          subtitle: Text('${dateTime(context, DateTime.tryParse('${m['created_at']}')?.toLocal())}\n${jsonEncode(m['payload'])}', maxLines: 4, overflow: TextOverflow.ellipsis),
        ),
    ]);
  }
}

class _EventTypeForm extends StatefulWidget {
  const _EventTypeForm({required this.run});
  final Future<Map<String, dynamic>?> Function(String, Map<String, dynamic>, [String?]) run;
  @override
  State<_EventTypeForm> createState() => _EventTypeFormState();
}

class _EventTypeFormState extends State<_EventTypeForm> {
  final _key = TextEditingController(), _label = TextEditingController();
  @override
  void dispose() {
    _key.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(key: const Key('xc-ev-key'), controller: _key, maxLength: 50, decoration: InputDecoration(labelText: s.t('xc_evCode'), hintText: 'ruche_lourde'), onChanged: (_) => setState(() {})),
          TextField(key: const Key('xc-ev-label'), controller: _label, maxLength: 120, decoration: InputDecoration(labelText: s.t('xc_evLabel')), onChanged: (_) => setState(() {})),
          FilledButton(
            key: const Key('xc-ev-save'),
            onPressed: _key.text.trim().length < 2 || _label.text.trim().length < 2
                ? null
                : () async {
                    final r = await widget.run('exchangeSaveEventType', {'key': _key.text.trim(), 'label': _label.text.trim()}, 'xc_evCreated');
                    if (r != null) {
                      _key.clear();
                      _label.clear();
                    }
                  },
            child: Text(s.t('xc_evCreate')),
          ),
        ]),
      ),
    );
  }
}

/// Nouveau raccordement : nom, type, rucher (capteur), limite par jour à saisir, note.
class ExchangeLinkFormScreen extends StatefulWidget {
  const ExchangeLinkFormScreen({super.key, this.apiaries = const []});
  final List<Map<String, dynamic>> apiaries;
  @override
  State<ExchangeLinkFormScreen> createState() => _ExchangeLinkFormScreenState();
}

class _ExchangeLinkFormScreenState extends State<ExchangeLinkFormScreen> {
  final _name = TextEditingController(), _note = TextEditingController(), _limit = TextEditingController();
  String _kind = 'hive_sensor';
  String? _apiary;
  @override
  void dispose() {
    for (final c in [_name, _note, _limit]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final limit = int.tryParse(_limit.text.trim());
    final ok = _name.text.trim().length >= 2 && (_kind != 'hive_sensor' || _apiary != null) && limit != null && limit >= 1 && limit <= 100000;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('xc_newLink'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        TextField(key: const Key('xc-f-name'), controller: _name, maxLength: 120, decoration: InputDecoration(labelText: s.t('xc_name')), onChanged: (_) => setState(() {})),
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const Key('xc-f-kind'),
          initialValue: _kind,
          decoration: InputDecoration(labelText: s.t('xc_type')),
          items: [for (final k in kXcKinds) DropdownMenuItem(value: k, child: Text(s.t('xc_kind_$k')))],
          onChanged: (v) => setState(() => _kind = v ?? _kind),
        ),
        if (_kind == 'hive_sensor')
          DropdownButtonFormField<String>(
            key: const Key('xc-f-apiary'),
            initialValue: _apiary,
            isExpanded: true,
            decoration: InputDecoration(labelText: s.t('xc_apiary')),
            items: [for (final a in widget.apiaries) DropdownMenuItem(value: '${a['id']}', child: Text('${a['name']}'))],
            onChanged: (v) => setState(() => _apiary = v),
          ),
        TextField(key: const Key('xc-f-limit'), controller: _limit, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('xc_limit')), onChanged: (_) => setState(() {})),
        TextField(controller: _note, maxLength: 1000, decoration: InputDecoration(labelText: s.t('xc_note'))),
        FilledButton(
          key: const Key('xc-f-save'),
          onPressed: !ok
              ? null
              : () => Navigator.pop(context, {
                    'name': _name.text.trim(),
                    'kind': _kind,
                    'apiary_id': _kind == 'hive_sensor' ? _apiary : null,
                    if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                    'daily_limit': limit,
                  }),
          child: Text(s.t('xc_create')),
        ),
      ]),
    );
  }
}

/// Règle telle que le serveur l'attend.
Map<String, dynamic> exchangeRulePayload(Map<String, dynamic> r) {
  final silence = r['trigger'] == 'silence';
  return {
    if (r['id'] != null) 'id': r['id'],
    'name': '${r['name'] ?? ''}'.trim(),
    'active': r['active'] == true,
    'link_id': r['link_id'],
    'link_kind': r['link_id'] == null ? r['link_kind'] : null,
    'trigger': silence ? 'silence' : 'message',
    'msg_type': silence || '${r['msg_type'] ?? ''}'.trim().isEmpty ? null : '${r['msg_type']}'.trim(),
    'silence_hours': silence ? r['silence_hours'] : null,
    'conditions': silence ? const [] : jsonList(r['conditions']),
    'actions': jsonList(r['actions']),
    'cooldown_minutes': r['cooldown_minutes'],
  };
}

/// Éditeur d'une règle d'échange. Nouvelle règle : éteinte, sans aucun chiffre pré-rempli.
class ExchangeRuleFormScreen extends StatefulWidget {
  const ExchangeRuleFormScreen({super.key, this.rule, this.links = const [], this.staff = const [], this.events = const []});
  final Map<String, dynamic>? rule;
  final List<Map<String, dynamic>> links, staff, events;
  @override
  State<ExchangeRuleFormScreen> createState() => _ExchangeRuleFormScreenState();
}

class _ExchangeRuleFormScreenState extends State<ExchangeRuleFormScreen> {
  late final _name = TextEditingController(text: '${widget.rule?['name'] ?? ''}');
  late final _msgType = TextEditingController(text: '${widget.rule?['msg_type'] ?? ''}');
  late bool _active = widget.rule?['active'] == true;
  late String _scope = widget.rule?['link_id'] != null ? 'link' : 'kind';
  late String? _link = widget.rule?['link_id'] as String?;
  late String _kind = kXcKinds.contains(widget.rule?['link_kind']) ? '${widget.rule!['link_kind']}' : 'hive_sensor';
  late String _trigger = widget.rule?['trigger'] == 'silence' ? 'silence' : 'message';
  late String _hours = widget.rule?['silence_hours'] == null ? '' : '${widget.rule!['silence_hours']}';
  late String _cooldown = widget.rule?['cooldown_minutes'] == null ? '' : '${widget.rule!['cooldown_minutes']}';
  late final List<Map<String, dynamic>> _conds = [for (final c in jsonList(widget.rule?['conditions'])) {...c}];
  late final List<Map<String, dynamic>> _acts = [for (final a in jsonList(widget.rule?['actions'])) {...a, if (a['roles'] is List) 'roles': [...a['roles'] as List], if (a['users'] is List) 'users': [...a['users'] as List]}];

  @override
  void dispose() {
    _name.dispose();
    _msgType.dispose();
    super.dispose();
  }

  num? _num(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(',', '.'));

  Map<String, dynamic>? _payload() {
    if (_name.text.trim().length < 2 || _acts.isEmpty) return null;
    if (_scope == 'link' && _link == null) return null;
    final cooldown = int.tryParse(_cooldown), hours = int.tryParse(_hours);
    if (cooldown == null || cooldown < 0 || cooldown > 10080) return null;
    if (_trigger == 'silence' && (hours == null || hours < 1 || hours > 720)) return null;
    final mt = _msgType.text.trim();
    if (mt.isNotEmpty && !RegExp(r'^[a-z][a-z0-9_.]{1,59}$').hasMatch(mt)) return null;
    final conds = <Map<String, dynamic>>[];
    if (_trigger == 'message') {
      for (final c in _conds) {
        final f = '${c['field'] ?? ''}'.trim();
        if (!RegExp(r'^[a-z][a-z0-9_]{0,59}$').hasMatch(f)) return null;
        switch (c['kind']) {
          case 'contains':
            if ('${c['text'] ?? ''}'.trim().isEmpty) return null;
            conds.add({'kind': 'contains', 'field': f, 'text': '${c['text']}'.trim()});
          case 'variation':
            final a = _num(c['amount']);
            if (a == null || a <= 0) return null;
            conds.add({'kind': 'variation', 'field': f, 'direction': c['direction'], 'amount': a});
          default:
            final v = _num(c['value']);
            if (v == null) return null;
            if (c['kind'] == 'repeat') {
              final n = int.tryParse('${c['count'] ?? ''}');
              if (n == null || n < 2 || n > 50) return null;
              conds.add({'kind': 'repeat', 'field': f, 'op': c['op'], 'value': v, 'count': n});
            } else {
              conds.add({'kind': 'threshold', 'field': f, 'op': c['op'], 'value': v});
            }
        }
      }
    }
    final acts = <Map<String, dynamic>>[];
    for (final a in _acts) {
      final title = '${a['title'] ?? ''}'.trim(), body = '${a['body'] ?? ''}'.trim();
      switch (a['kind']) {
        case 'alert':
          final roles = [for (final r in (a['roles'] as List? ?? const [])) '$r'], users = [for (final u in (a['users'] as List? ?? const [])) '$u'];
          if (title.length < 2 || (roles.isEmpty && users.isEmpty && a['apiary_owner'] != true)) return null;
          acts.add({'kind': 'alert', 'title': title, if (body.isNotEmpty) 'body': body, 'roles': roles, 'users': users, 'apiary_owner': a['apiary_owner'] == true});
        case 'task':
          if (title.length < 2 || a['assignee'] == null) return null;
          acts.add({'kind': 'task', 'title': title, if (body.isNotEmpty) 'body': body, 'assignee': a['assignee'], 'priority': a['priority'] ?? 'medium'});
        case 'note':
          if ('${a['text'] ?? ''}'.trim().length < 2) return null;
          acts.add({'kind': 'note', 'text': '${a['text']}'.trim()});
        case 'emit':
          if (a['event'] == null) return null;
          acts.add({'kind': 'emit', 'event': a['event']});
      }
    }
    return exchangeRulePayload({
      'id': widget.rule?['id'],
      'name': _name.text,
      'active': _active,
      'link_id': _scope == 'link' ? _link : null,
      'link_kind': _scope == 'kind' ? _kind : null,
      'trigger': _trigger,
      'msg_type': mt,
      'silence_hours': hours,
      'conditions': conds,
      'actions': acts,
      'cooldown_minutes': cooldown,
    });
  }

  Widget _numField(String key, String label, String value, void Function(String) set, {bool decimal = false}) => SizedBox(
        width: 150,
        child: TextFormField(
          key: Key(key),
          initialValue: value,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal, signed: decimal),
          decoration: InputDecoration(labelText: label),
          onChanged: (v) => setState(() => set(v.trim())),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final body = _payload();
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.rule == null ? 'xc_ruleNew' : 'xc_ruleEdit'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        TextField(key: const Key('xc-r-name'), controller: _name, maxLength: 120, decoration: InputDecoration(labelText: s.t('xc_ruleName')), onChanged: (_) => setState(() {})),
        Text(s.t('xc_scope'), style: Theme.of(context).textTheme.titleSmall),
        SegmentedButton<String>(
          segments: [ButtonSegment(value: 'kind', label: Text(s.t('xc_scopeKind'))), ButtonSegment(value: 'link', label: Text(s.t('xc_scopeLink')))],
          selected: {_scope},
          onSelectionChanged: (v) => setState(() => _scope = v.first),
        ),
        if (_scope == 'kind')
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _kind,
            decoration: InputDecoration(labelText: s.t('xc_type')),
            items: [for (final k in kXcKinds) DropdownMenuItem(value: k, child: Text(s.t('xc_kind_$k')))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          )
        else
          DropdownButtonFormField<String>(
            key: const Key('xc-r-link'),
            initialValue: _link,
            isExpanded: true,
            decoration: InputDecoration(labelText: s.t('xc_link')),
            items: [for (final l in widget.links) DropdownMenuItem(value: '${l['id']}', child: Text('${l['name']}'))],
            onChanged: (v) => setState(() => _link = v),
          ),
        const SizedBox(height: 8),
        Text(s.t('xc_when'), style: Theme.of(context).textTheme.titleSmall),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          DropdownButton<String>(
            value: _trigger,
            items: [DropdownMenuItem(value: 'message', child: Text(s.t('xc_whenMessage'))), DropdownMenuItem(value: 'silence', child: Text(s.t('xc_whenSilence')))],
            onChanged: (v) => setState(() => _trigger = v ?? _trigger),
          ),
          if (_trigger == 'silence') _numField('xc-r-hours', s.t('xc_hours'), _hours, (v) => _hours = v),
        ]),
        if (_trigger == 'message') ...[
          TextField(controller: _msgType, decoration: InputDecoration(labelText: s.t('xc_msgType'), hintText: 'telemetry'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          Text(s.t('xc_conditions'), style: Theme.of(context).textTheme.titleSmall),
          for (final (i, c) in _conds.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(s.t('xc_k_${c['kind']}'), style: Theme.of(context).textTheme.labelLarge),
                  SizedBox(
                    width: 150,
                    child: TextFormField(
                      key: Key('xc-c-field-$i'),
                      initialValue: '${c['field'] ?? ''}',
                      decoration: InputDecoration(labelText: s.t('xc_field'), hintText: 'weight_kg'),
                      onChanged: (v) => setState(() => c['field'] = v.trim()),
                    ),
                  ),
                  if (c['kind'] == 'threshold' || c['kind'] == 'repeat') ...[
                    DropdownButton<String>(
                      value: '${c['op']}',
                      items: [for (final e in _ops.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                      onChanged: (v) => setState(() => c['op'] = v),
                    ),
                    _numField('xc-c-value-$i', s.t('xc_value'), '${c['value'] ?? ''}', (v) => c['value'] = v, decimal: true),
                  ],
                  if (c['kind'] == 'repeat') _numField('xc-c-count-$i', s.t('xc_count'), '${c['count'] ?? ''}', (v) => c['count'] = v),
                  if (c['kind'] == 'variation') ...[
                    DropdownButton<String>(
                      value: '${c['direction']}',
                      items: [DropdownMenuItem(value: 'drop', child: Text(s.t('xc_drop'))), DropdownMenuItem(value: 'rise', child: Text(s.t('xc_rise')))],
                      onChanged: (v) => setState(() => c['direction'] = v),
                    ),
                    _numField('xc-c-amount-$i', s.t('xc_amount'), '${c['amount'] ?? ''}', (v) => c['amount'] = v, decimal: true),
                  ],
                  if (c['kind'] == 'contains')
                    SizedBox(
                      width: 200,
                      child: TextFormField(initialValue: '${c['text'] ?? ''}', maxLength: 100, decoration: InputDecoration(labelText: s.t('xc_text')), onChanged: (v) => setState(() => c['text'] = v)),
                    ),
                  TextButton(onPressed: () => setState(() => _conds.removeAt(i)), child: Text(s.t('xc_remove'))),
                ]),
              ),
            ),
          if (_conds.length < 10)
            Wrap(spacing: 6, children: [
              for (final k in ['threshold', 'variation', 'repeat', 'contains'])
                ActionChip(
                  key: Key('xc-add-c-$k'),
                  label: Text('+ ${s.t('xc_k_$k')}'),
                  onPressed: () => setState(() => _conds.add({
                        'kind': k,
                        'field': '',
                        if (k == 'threshold' || k == 'repeat') 'op': 'gte',
                        if (k == 'variation') 'direction': 'drop',
                      })),
                ),
            ]),
        ],
        const SizedBox(height: 8),
        Text(s.t('xc_then'), style: Theme.of(context).textTheme.titleSmall),
        for (final (i, a) in _acts.indexed) _action(i, a),
        if (_acts.length < 10)
          Wrap(spacing: 6, children: [
            for (final k in ['alert', 'task', 'note', if (widget.events.isNotEmpty) 'emit'])
              ActionChip(
                key: Key('xc-add-a-$k'),
                label: Text('+ ${s.t('xc_a_$k')}'),
                onPressed: () => setState(() => _acts.add(switch (k) {
                      'alert' => {'kind': k, 'title': '', 'body': '', 'roles': <String>[], 'users': <String>[], 'apiary_owner': false},
                      'task' => {'kind': k, 'title': '', 'body': '', 'assignee': null, 'priority': 'medium'},
                      'note' => {'kind': k, 'text': ''},
                      _ => {'kind': k, 'event': null},
                    })),
              ),
          ]),
        Text(s.t('xc_noMoney'), style: Theme.of(context).textTheme.bodySmall),
        _numField('xc-r-cooldown', s.t('xc_cooldown'), _cooldown, (v) => _cooldown = v),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: Text(s.t('xc_ruleActive'))),
        FilledButton(key: const Key('xc-r-save'), onPressed: body == null ? null : () => Navigator.pop(context, body), child: Text(s.t('xc_ruleSave'))),
      ]),
    );
  }

  Widget _action(int i, Map<String, dynamic> a) {
    final s = S.of(context);
    final roles = (a['roles'] ??= <dynamic>[]) as List;
    final users = (a['users'] ??= <dynamic>[]) as List;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(s.t('xc_a_${a['kind']}'), style: Theme.of(context).textTheme.labelLarge)),
            TextButton(onPressed: () => setState(() => _acts.removeAt(i)), child: Text(s.t('xc_remove'))),
          ]),
          if (a['kind'] == 'alert' || a['kind'] == 'task') ...[
            TextFormField(key: Key('xc-a-title-$i'), initialValue: '${a['title'] ?? ''}', maxLength: 120, decoration: InputDecoration(labelText: s.t('xc_aTitle')), onChanged: (v) => setState(() => a['title'] = v)),
            TextFormField(initialValue: '${a['body'] ?? ''}', maxLength: 300, decoration: InputDecoration(labelText: s.t('xc_aBody')), onChanged: (v) => setState(() => a['body'] = v)),
          ],
          if (a['kind'] == 'alert') ...[
            Text(s.t('xc_recipients'), style: Theme.of(context).textTheme.labelMedium),
            Wrap(spacing: 6, children: [
              for (final r in _ruleRoles)
                FilterChip(
                  key: Key('xc-a-role-$i-$r'),
                  label: Text(s.t('xc_role_$r')),
                  selected: roles.contains(r),
                  onSelected: (v) => setState(() => v ? roles.add(r) : roles.remove(r)),
                ),
              for (final p in widget.staff)
                FilterChip(label: Text('${p['name'] ?? '—'}'), selected: users.contains(p['id']), onSelected: (v) => setState(() => v ? users.add(p['id']) : users.remove(p['id']))),
              FilterChip(label: Text(s.t('xc_apiaryOwner')), selected: a['apiary_owner'] == true, onSelected: (v) => setState(() => a['apiary_owner'] = v)),
            ]),
          ],
          if (a['kind'] == 'task') ...[
            DropdownButtonFormField<String>(
              initialValue: widget.staff.any((p) => p['id'] == a['assignee']) ? '${a['assignee']}' : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.t('xc_assignee')),
              items: [for (final p in widget.staff) DropdownMenuItem(value: '${p['id']}', child: Text('${p['name'] ?? '—'}'))],
              onChanged: (v) => setState(() => a['assignee'] = v),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: '${a['priority'] ?? 'medium'}',
              decoration: InputDecoration(labelText: s.t('xc_priority')),
              items: [for (final p in ['low', 'medium', 'high']) DropdownMenuItem(value: p, child: Text(s.t('xc_prio_$p')))],
              onChanged: (v) => setState(() => a['priority'] = v),
            ),
          ],
          if (a['kind'] == 'note')
            TextFormField(initialValue: '${a['text'] ?? ''}', maxLength: 300, decoration: InputDecoration(labelText: s.t('xc_noteText')), onChanged: (v) => setState(() => a['text'] = v)),
          if (a['kind'] == 'emit')
            DropdownButtonFormField<String>(
              initialValue: widget.events.any((e) => 'custom.${e['key']}' == a['event'] || e['key'] == a['event']) ? '${a['event']}' : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.t('xc_event')),
              items: [
                for (final e in widget.events)
                  DropdownMenuItem(value: '${e['key']}'.startsWith('custom.') ? '${e['key']}' : 'custom.${e['key']}', child: Text('${e['label']}')),
              ],
              onChanged: (v) => setState(() => a['event'] = v),
            ),
        ]),
      ),
    );
  }
}
