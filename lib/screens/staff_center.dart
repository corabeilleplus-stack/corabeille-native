// Documents et messages (parité du 28/12/2026) : même centre que le site (/admin/documents) :
// journal des envois (destinataire masqué), registre des documents numérotés avec leur PDF scellé,
// modèles par nature de message, réglages. Lecture : administration et comptabilité ; modification :
// administration (vérifiée par le serveur).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';

const kCenterRoles = {'admin', 'accountant'};
const _memberChannels = ['app', 'email', 'whatsapp', 'sms'];
const _guestChannels = ['email', 'whatsapp', 'sms'];
const _variables = ['nom', 'montant', 'numero', 'date', 'echeance', 'objet', 'lien', 'detail'];

String centerErr(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('ce_errors_${e.message}')) return s.t('ce_errors_${e.message}');
  if (e is ApiError && e.message != null && RegExp(r'^[a-z_]+$').hasMatch(e.message!)) return s.t('ce_errors_failed');
  return errorText(context, e);
}

/// Boîte de la nature parmi celles de la messagerie (« commandes » → « commande »).
String mailboxValue(List<Map<String, dynamic>> boxes, String code) {
  final keys = boxes.map((b) => '${b['key']}').toList();
  if (keys.contains(code)) return code;
  final single = code.replaceFirst(RegExp(r's$'), '');
  return keys.contains(single) ? single : code;
}

class StaffCenterScreen extends StatefulWidget {
  const StaffCenterScreen({super.key});
  @override
  State<StaffCenterScreen> createState() => _StaffCenterScreenState();
}

class _StaffCenterScreenState extends State<StaffCenterScreen> {
  String _tab = 'journal', _status = 'all';
  Map<String, dynamic>? _d;
  Object? _error;
  String? _open;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('centerBoard', {'status': _status}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<bool> _save(String fn, Map<String, dynamic> body) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn(fn, body);
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('ce_saved'))));
      await _load();
      return true;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(centerErr(context, e))));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(centerErr(context, _error!))));
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('ce_subtitle'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final t in ['journal', 'documents', 'templates', 'settings'])
              ChoiceChip(key: Key('ce-tab-$t'), label: Text(s.t('ce_tabs_$t')), selected: _tab == t, onSelected: (_) => setState(() => _tab = t)),
          ]),
          const SizedBox(height: 8),
          ...switch (_tab) {
            'documents' => _documents(d),
            'templates' => _templates(d),
            'settings' => [_CenterSettings(key: ValueKey(d['settings'].toString()), d: d, onSave: (v) => _save('centerSettingsSave', v))],
            _ => _journal(d),
          },
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('ce_title'))), body: body);
  }

  List<Widget> _journal(Map<String, dynamic> d) {
    final s = S.of(context);
    final labels = {for (final n in jsonList(d['natures'])) '${n['code']}': '${n['label']}'};
    final counts = d['counts'] is Map ? jsonMap(d['counts']) : const <String, dynamic>{};
    final outbox = jsonList(d['outbox']);
    return [
      Wrap(spacing: 6, children: [
        for (final st in ['queued', 'sending', 'sent', 'failed']) Chip(label: Text('${s.t('ce_status_$st')} : ${counts[st] ?? 0}')),
      ]),
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: const Key('ce-status'),
        initialValue: _status,
        decoration: InputDecoration(labelText: s.t('ce_filter')),
        items: [for (final st in ['all', 'queued', 'sending', 'sent', 'failed']) DropdownMenuItem(value: st, child: Text(s.t('ce_status_$st')))],
        onChanged: (v) {
          setState(() => _status = v ?? 'all');
          unawaited(_load());
        },
      ),
      const SizedBox(height: 6),
      if (outbox.isEmpty) EmptyState(s.t('ce_noMessage')),
      for (final m in outbox)
        Card(
          key: Key('ce-m-${m['id']}'),
          child: ListTile(
            title: Text('${m['subject'] ?? ''}'),
            subtitle: Text([
              '${labels['${m['nature']}'] ?? m['nature']} · ${s.has('ce_channels_${m['channel']}') ? s.t('ce_channels_${m['channel']}') : m['channel']} · ${m['to_hash'] ?? ''}',
              [
                dateTime(context, DateTime.tryParse('${m['created_at']}')?.toLocal()),
                if (m['sent_at'] != null) s.t('ce_sentAt', {'date': dateTime(context, DateTime.tryParse('${m['sent_at']}')?.toLocal())}),
                if ((asIntOrNull(m['attempts']) ?? 0) > 1) s.t('ce_attempts', {'count': '${m['attempts']}'}),
                if (m['error'] != null) s.has('ce_sendErrors_${m['error']}') ? s.t('ce_sendErrors_${m['error']}') : '${m['error']}',
              ].join(' · '),
            ].join('\n')),
            trailing: Chip(label: Text(s.has('ce_status_${m['status']}') ? s.t('ce_status_${m['status']}') : '${m['status']}')),
          ),
        ),
    ];
  }

  List<Widget> _documents(Map<String, dynamic> d) {
    final s = S.of(context);
    final docs = jsonList(d['documents']);
    if (docs.isEmpty) return [EmptyState(s.t('ce_noDocument'))];
    return [
      for (final doc in docs)
        Card(
          key: Key('ce-d-${doc['id']}'),
          child: ListTile(
            title: Text('${doc['number']} · ${doc['title'] ?? ''}'),
            subtitle: Text([
              [doc['recipient_company'], doc['recipient_name']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
              dateTime(context, DateTime.tryParse('${doc['issued_at']}')?.toLocal(), time: false),
              if (doc['amount_xof'] != null) fcfa(context, asIntOrNull(doc['amount_xof'])),
              if (doc['status'] != null) s.has('ce_docStatus_${doc['status']}') ? s.t('ce_docStatus_${doc['status']}') : '${doc['status']}',
            ].where((x) => x.isNotEmpty).join(' · ')),
            trailing: doc['has_pdf'] == true
                ? TextButton(
                    key: Key('ce-pdf-${doc['id']}'),
                    onPressed: () async {
                      try {
                        final r = jsonMap(await AppScope.of(context).api.fn('documentPdfUrl', {'id': doc['id']}));
                        if (mounted && r['url'] != null) await openDoc(context, '${r['url']}');
                      } catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(centerErr(context, e))));
                      }
                    },
                    child: Text(s.t('ce_openPdf')),
                  )
                : Text(s.t('ce_pdfPending'), style: Theme.of(context).textTheme.bodySmall),
          ),
        ),
    ];
  }

  List<Widget> _templates(Map<String, dynamic> d) {
    final s = S.of(context);
    final admin = d['is_admin'] == true;
    final boxes = jsonList(d['mailboxes']);
    String ch(dynamic list) => [for (final c in (list as List? ?? const [])) s.has('ce_channels_$c') ? s.t('ce_channels_$c') : '$c'].join(', ');
    return [
      Text(s.t('ce_templatesHelp'), style: Theme.of(context).textTheme.bodySmall),
      Text('${s.t('ce_variables')} ${_variables.map((v) => '{$v}').join(' ')}', style: Theme.of(context).textTheme.bodySmall),
      for (final n in jsonList(d['natures']))
        Card(
          key: Key('ce-n-${n['code']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${n['label']}', style: Theme.of(context).textTheme.titleSmall),
              Text([
                s.has('ce_families_${n['family']}') ? s.t('ce_families_${n['family']}') : '${n['family']}',
                if (n['needs_trace'] == true) s.t('ce_trace'),
                if (n['marketing'] == true) s.t('ce_consentOnly'),
                if (n['active'] != true) s.t('ce_off'),
              ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
              Text('${s.t('ce_members')} : ${ch(n['channels_member'])} · ${s.t('ce_guests')} : ${ch(n['channels_guest'])}', style: Theme.of(context).textTheme.bodySmall),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('ce-open-${n['code']}'),
                  onPressed: () => setState(() => _open = _open == n['code'] ? null : '${n['code']}'),
                  child: Text(s.t(_open == n['code'] ? 'ce_close' : admin ? 'ce_edit' : 'ce_view')),
                ),
              ),
              if (_open == n['code'])
                _NatureForm(
                  n: n,
                  boxes: boxes,
                  canEdit: admin,
                  onSave: (v) async {
                    if (await _save('centerNatureSave', v) && mounted) setState(() => _open = null);
                  },
                ),
            ]),
          ),
        ),
    ];
  }
}

class _NatureForm extends StatefulWidget {
  const _NatureForm({required this.n, required this.boxes, required this.canEdit, required this.onSave});
  final Map<String, dynamic> n;
  final List<Map<String, dynamic>> boxes;
  final bool canEdit;
  final Future<void> Function(Map<String, dynamic>) onSave;
  @override
  State<_NatureForm> createState() => _NatureFormState();
}

class _NatureFormState extends State<_NatureForm> {
  late final _subject = TextEditingController(text: '${widget.n['subject'] ?? ''}');
  late final _body = TextEditingController(text: '${widget.n['body'] ?? ''}');
  late final _button = TextEditingController(text: '${widget.n['button_label'] ?? ''}');
  late final List<String> _member = [for (final c in (widget.n['channels_member'] as List? ?? const [])) '$c'];
  late final List<String> _guest = [for (final c in (widget.n['channels_guest'] as List? ?? const [])) '$c'];
  late String _mailbox = mailboxValue(widget.boxes, '${widget.n['mailbox'] ?? ''}');
  late bool _active = widget.n['active'] == true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_subject, _body, _button]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ro = !widget.canEdit;
    final ready = _subject.text.trim().length >= 3 && _body.text.trim().length >= 10 && _member.contains('app') && _guest.isNotEmpty;
    final boxKeys = widget.boxes.map((b) => '${b['key']}').toList();
    Widget checks(String title, List<String> options, List<String> value, {List<String> locked = const []}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          Wrap(spacing: 6, children: [
            for (final c in options)
              FilterChip(
                key: Key('ce-ch-$title-$c'),
                label: Text(s.t('ce_channels_$c')),
                selected: value.contains(c),
                onSelected: ro || locked.contains(c) ? null : (v) => setState(() => v ? value.add(c) : value.remove(c)),
              ),
          ]),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(key: const Key('ce-f-subject'), controller: _subject, readOnly: ro, maxLength: 200, decoration: InputDecoration(labelText: s.t('ce_subject')), onChanged: (_) => setState(() {})),
      TextField(key: const Key('ce-f-body'), controller: _body, readOnly: ro, maxLines: 8, maxLength: 6000, decoration: InputDecoration(labelText: s.t('ce_body'), border: const OutlineInputBorder()), onChanged: (_) => setState(() {})),
      TextField(controller: _button, readOnly: ro, maxLength: 60, decoration: InputDecoration(labelText: s.t('ce_button'))),
      DropdownButtonFormField<String>(
        initialValue: _mailbox,
        isExpanded: true,
        decoration: InputDecoration(labelText: s.t('ce_mailbox')),
        items: [
          if (!boxKeys.contains(_mailbox)) DropdownMenuItem(value: _mailbox, child: Text(_mailbox)),
          for (final b in widget.boxes) DropdownMenuItem(value: '${b['key']}', child: Text('${b['address']}')),
        ],
        onChanged: ro ? null : (v) => setState(() => _mailbox = v ?? _mailbox),
      ),
      const SizedBox(height: 6),
      checks(s.t('ce_members'), _memberChannels, _member, locked: const ['app']),
      checks(s.t('ce_guests'), _guestChannels, _guest),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: ro ? null : (v) => setState(() => _active = v), title: Text(s.t('ce_active'))),
      if (widget.n['marketing'] == true) Text(s.t('ce_marketingNote'), style: Theme.of(context).textTheme.bodySmall),
      if (widget.canEdit)
        FilledButton(
          key: const Key('ce-f-save'),
          onPressed: !ready || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await widget.onSave({
                    'code': widget.n['code'],
                    'subject': _subject.text.trim(),
                    'body': _body.text.trim(),
                    'button_label': _button.text.trim(),
                    'channels_member': _member,
                    'channels_guest': _guest,
                    'mailbox': _mailbox,
                    'active': _active,
                  });
                  if (mounted) setState(() => _busy = false);
                },
          child: Text(s.t('ce_save')),
        ),
    ]);
  }
}

/// Réglages : valeurs en vigueur (le nom d'expéditeur par défaut est celui de la marque).
class _CenterSettings extends StatefulWidget {
  const _CenterSettings({super.key, required this.d, required this.onSave});
  final Map<String, dynamic> d;
  final Future<bool> Function(Map<String, dynamic>) onSave;
  @override
  State<_CenterSettings> createState() => _CenterSettingsState();
}

class _CenterSettingsState extends State<_CenterSettings> {
  late final Map<String, dynamic> _s = widget.d['settings'] is Map ? jsonMap(widget.d['settings']) : const {};
  late final _sender = TextEditingController(text: '${_s['sender_name'] ?? 'CORABEILLE'}');
  late final _signature = TextEditingController(text: '${_s['signature'] ?? ''}');
  late final _footer = TextEditingController(text: '${_s['legal_footer'] ?? ''}');
  late bool _consent = _s['whatsapp_needs_consent'] != false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_sender, _signature, _footer]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ro = widget.d['is_admin'] != true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(key: const Key('ce-s-sender'), controller: _sender, readOnly: ro, maxLength: 60, decoration: InputDecoration(labelText: s.t('ce_sender')), onChanged: (_) => setState(() {})),
          TextField(controller: _signature, readOnly: ro, maxLines: 3, maxLength: 600, decoration: InputDecoration(labelText: s.t('ce_signature'), hintText: s.t('ce_signaturePlaceholder'))),
          TextField(controller: _footer, readOnly: ro, maxLines: 3, maxLength: 600, decoration: InputDecoration(labelText: s.t('ce_footer'), hintText: s.t('ce_footerPlaceholder'))),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _consent, onChanged: ro ? null : (v) => setState(() => _consent = v), title: Text(s.t('ce_whatsappConsent'))),
          if (!ro)
            FilledButton(
              key: const Key('ce-s-save'),
              onPressed: _busy || _sender.text.trim().length < 2
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      await widget.onSave({
                        'sender_name': _sender.text.trim(),
                        'signature': _signature.text.trim(),
                        'legal_footer': _footer.text.trim(),
                        'whatsapp_needs_consent': _consent,
                      });
                      if (mounted) setState(() => _busy = false);
                    },
              child: Text(s.t('ce_save')),
            ),
        ]),
      ),
    );
  }
}
