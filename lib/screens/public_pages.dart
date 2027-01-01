// Pages publiques du site dans l'application native (parité du 28/12/2026) : mêmes données et mêmes
// règles que corabeille.com, par les fonctions du serveur.
//  • ContactScreen       : coordonnées officielles et formulaire (pièces jointes) — /contact.
//  • ServicesScreen      : services publiés, puis la fiche et sa demande — /services, /services/:slug.
//  • OpportunitiesScreen : offres publiées, puis la fiche et la candidature — /opportunites, /opportunites/:slug.
// Le formulaire part avec le compte de la personne (memberRequestSubmit : sans captcha, 5 par heure) ;
// sans compte, l'application propose de se connecter et laisse les coordonnées directes.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Coordonnées officielles (les mêmes que le site : src/components/contact/contactLinks.js).
const kContactPhone = '+2290169927070';
const kContactPhoneLabel = '+229 01 69 92 70 70';
// Numéro béninois à 10 chiffres (depuis le 30/11/2024), comme le site (audit 31/12/2026).
const kContactWhatsapp = 'https://wa.me/2290169927070';
const kContactEmail = 'info@corabeille.com';

Future<void> _open(Uri uri) async {
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Coordonnées d'une boîte (service, offre) ou, à défaut, celles de CORABEILLE.
class ContactChannels extends StatelessWidget {
  const ContactChannels({super.key, this.mailbox, this.phone});
  final Map<String, dynamic>? mailbox;
  final String? phone;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final tel = (phone ?? mailbox?['phone'] ?? '').toString().trim();
    final wa = (mailbox?['whatsapp'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final mail = (mailbox?['address'] ?? '').toString().trim();
    return ListGroup(children: [
      CompactTile(
        icon: Icons.call_outlined,
        title: tel.isEmpty ? kContactPhoneLabel : tel,
        subtitle: s.t('pp_call'),
        onTap: () => _open(Uri.parse('tel:${tel.isEmpty ? kContactPhone : tel.replaceAll(' ', '')}')),
      ),
      CompactTile(
        icon: Icons.chat_outlined,
        title: s.t('pp_whatsapp'),
        onTap: () => _open(Uri.parse(wa.isEmpty ? kContactWhatsapp : 'https://wa.me/$wa')),
      ),
      CompactTile(
        icon: Icons.mail_outline,
        title: mail.isEmpty ? kContactEmail : mail,
        subtitle: s.t('pp_email'),
        onTap: () => _open(Uri.parse('mailto:${mail.isEmpty ? kContactEmail : mail}')),
      ),
    ]);
  }
}

/// Formulaire d'une demande (contact, service, candidature), envoyé avec le compte.
class RequestFormScreen extends StatefulWidget {
  const RequestFormScreen({super.key, required this.sourceType, this.sourceId, this.title});
  final String sourceType; // contact | service | opportunite
  final String? sourceId;
  final String? title;
  @override
  State<RequestFormScreen> createState() => _RequestFormScreenState();
}

const _attachTypes = {'application/pdf', 'image/jpeg', 'image/png'};

class _RequestFormScreenState extends State<RequestFormScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _org = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  final _files = <Map<String, dynamic>>[];
  bool _consent = false;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_prefill());
    }
  }

  /// Nom, e-mail et numéro du compte, modifiables.
  Future<void> _prefill() async {
    try {
      final a = jsonMap(await AppScope.of(context).api.fn('accountGet', {}));
      if (!mounted) return;
      setState(() {
        if (_name.text.isEmpty) _name.text = '${a['full_name'] ?? ''}';
        if (_email.text.isEmpty) _email.text = '${a['email'] ?? ''}';
        if (_phone.text.isEmpty && a['phone'] != null) _phone.text = '${a['phone']}';
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _org, _subject, _body]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _attach() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: _attachTypes, maxBytes: 5 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final name = m.name.length > 120 ? m.name.substring(m.name.length - 120) : m.name;
      final slot = jsonMap(await api.fn('requestUploadSlot', {'name': name, 'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, {'bucket': 'inbox-attachments', 'path': slot['path'], 'token': slot['token']}, m);
      if (mounted) setState(() => _files.add({'path': path, 'name': name, 'type': m.type, 'size': m.bytes.length}));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _valid =>
      _consent &&
      _name.text.trim().length >= 2 &&
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim()) &&
      _body.text.trim().length >= 10;

  Future<void> _send() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('memberRequestSubmit', {
        'source_type': widget.sourceType,
        if (widget.sourceId != null) 'source_id': widget.sourceId,
        'sender_name': _name.text.trim(),
        'sender_email': _email.text.trim(),
        if (_phone.text.trim().isNotEmpty) 'sender_phone': _phone.text.trim(),
        if (_org.text.trim().isNotEmpty) 'organisation': _org.text.trim(),
        if (widget.sourceType == 'contact' && _subject.text.trim().isNotEmpty) 'subject': _subject.text.trim(),
        'body': _body.text.trim(),
        'consent': true,
        if (_files.isNotEmpty) 'attachments': _files,
      }));
      if (!mounted) return;
      final ref = '${r['reference'] ?? ''}';
      _snack(context, ref.isEmpty ? s.t('pp_sent') : s.t('pp_sentRef', {'r': ref}));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    InputDecoration deco(String k) => InputDecoration(labelText: s.t(k), border: const OutlineInputBorder());
    Widget field(TextEditingController c, String k, {Key? key, int lines = 1, int? max, TextInputType? type}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: key,
            controller: c,
            maxLines: lines,
            maxLength: max,
            keyboardType: type,
            decoration: deco(k),
            onChanged: (_) => setState(() {}),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? s.t('pp_write'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        field(_name, 'pp_name', key: const Key('pp-name'), max: 120),
        field(_email, 'pp_emailField', key: const Key('pp-email'), max: 200, type: TextInputType.emailAddress),
        field(_phone, 'pp_phone', max: 30, type: TextInputType.phone),
        field(_org, 'pp_org', max: 160),
        if (widget.sourceType == 'contact') field(_subject, 'pp_subject', max: 200),
        field(_body, widget.sourceType == 'opportunite' ? 'pp_motivation' : 'pp_message',
            key: const Key('pp-body'), lines: 6, max: 8000),
        for (final f in _files)
          CompactTile(
            icon: Icons.attach_file,
            title: '${f['name']}',
            trailing: IconButton(
              tooltip: s.t('pp_remove'),
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _files.remove(f)),
            ),
          ),
        if (_files.length < 3)
          TextButton.icon(
            onPressed: _busy ? null : _attach,
            icon: const Icon(Icons.attach_file),
            label: Text(s.t(widget.sourceType == 'opportunite' ? 'pp_attachCv' : 'pp_attach')),
          ),
        CheckboxListTile(
          key: const Key('pp-consent'),
          value: _consent,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(s.t('pp_consent')),
          onChanged: (v) => setState(() => _consent = v ?? false),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('pp-send'),
          onPressed: _busy || !_valid ? null : _send,
          child: Text(s.t('pp_send')),
        ),
      ]),
    );
  }
}

/// Bouton « Écrire » : formulaire si la personne est connectée, sinon invitation à se connecter.
class _WriteButton extends StatelessWidget {
  const _WriteButton({required this.sourceType, this.sourceId, this.label, this.title});
  final String sourceType;
  final String? sourceId;
  final String? label;
  final String? title;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final signedIn = AppScope.of(context).auth.signedIn;
    if (!signedIn) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.login),
          title: Text(s.t('pp_signInToWrite')),
          trailing: FilledButton(
            key: const Key('pp-sign-in'),
            onPressed: () => context.push('/moi'),
            child: Text(s.t('pp_signIn')),
          ),
        ),
      );
    }
    return FilledButton.icon(
      key: const Key('pp-write'),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => RequestFormScreen(sourceType: sourceType, sourceId: sourceId, title: title),
      )),
      icon: const Icon(Icons.edit_outlined),
      label: Text(label ?? s.t('pp_write')),
    );
  }
}

// ── Contact ─────────────────────────────────────────────────────────────────────────────────────────────
class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('pp_contact'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(s.t('pp_contactIntro')),
        const SizedBox(height: 12),
        const ContactChannels(),
        const SizedBox(height: 16),
        const _WriteButton(sourceType: 'contact'),
      ]),
    );
  }
}

// ── Listes chargées depuis le serveur ───────────────────────────────────────────────────────────────────
abstract class _PublicList extends StatefulWidget {
  const _PublicList({super.key});
}

abstract class _PublicListState<T extends _PublicList> extends State<T> {
  List<Map<String, dynamic>>? items;
  Object? error;
  bool _started = false;
  String get fnName;
  String get title;
  String get empty;
  Widget tile(BuildContext context, Map<String, dynamic> it);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(load());
    }
  }

  Future<void> load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fnName, {}));
      if (mounted) setState(() => (items = jsonList(r['items']), error = null));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final list = items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t(title))),
      body: error != null
          ? Center(child: ErrorState(error!, onRetry: load))
          : list == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: load,
                  child: list.isEmpty
                      ? ListView(children: [EmptyState(s.t(empty))])
                      : ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                          ListGroup(children: [for (final it in list) tile(context, it)]),
                        ]),
                ),
    );
  }
}

// ── Services ────────────────────────────────────────────────────────────────────────────────────────────
class ServicesScreen extends _PublicList {
  const ServicesScreen({super.key});
  @override
  State<ServicesScreen> createState() => _ServicesState();
}

class _ServicesState extends _PublicListState<ServicesScreen> {
  @override
  String get fnName => 'publicServices';
  @override
  String get title => 'pp_services';
  @override
  String get empty => 'pp_noServices';
  @override
  Widget tile(BuildContext context, Map<String, dynamic> it) => CompactTile(
        key: Key('pp-service-${it['slug']}'),
        icon: Icons.handyman_outlined,
        title: '${it['title'] ?? ''}',
        subtitle: it['summary'] == null ? null : '${it['summary']}',
        onTap: () => context.push('/services/${it['slug']}'),
      );
}

// ── Opportunités ────────────────────────────────────────────────────────────────────────────────────────
class OpportunitiesScreen extends _PublicList {
  const OpportunitiesScreen({super.key});
  @override
  State<OpportunitiesScreen> createState() => _OpportunitiesState();
}

class _OpportunitiesState extends _PublicListState<OpportunitiesScreen> {
  @override
  String get fnName => 'publicOpportunities';
  @override
  String get title => 'pp_opportunities';
  @override
  String get empty => 'pp_noOpportunities';
  @override
  Widget tile(BuildContext context, Map<String, dynamic> it) {
    final s = S.of(context);
    final closed = it['is_closed'] == true || _past(it['deadline']);
    final meta = [
      if (it['location'] != null) '${it['location']}',
      if (it['deadline'] != null) s.t('pp_deadline', {'d': _day(it['deadline'])}),
      if (closed) s.t('pp_closed'),
    ].join(' · ');
    return CompactTile(
      key: Key('pp-opp-${it['slug']}'),
      icon: Icons.work_outline,
      title: '${it['title'] ?? ''}',
      subtitle: meta.isEmpty ? (it['summary'] == null ? null : '${it['summary']}') : meta,
      onTap: () => context.push('/opportunites/${it['slug']}'),
    );
  }
}

String _day(dynamic v) {
  final d = DateTime.tryParse('$v');
  if (d == null) return '$v';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

bool _past(dynamic v) {
  final d = DateTime.tryParse('$v');
  if (d == null) return false;
  final today = DateTime.now();
  return DateTime(d.year, d.month, d.day).isBefore(DateTime(today.year, today.month, today.day));
}

// ── Fiche (service ou offre) ────────────────────────────────────────────────────────────────────────────
class PublicItemScreen extends StatefulWidget {
  const PublicItemScreen({super.key, required this.kind, required this.slug});
  final String kind; // service | opportunite
  final String slug;
  @override
  State<PublicItemScreen> createState() => _PublicItemScreenState();
}

class _PublicItemScreenState extends State<PublicItemScreen> {
  Map<String, dynamic>? item;
  Object? error;
  bool _loaded = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(load());
    }
  }

  Future<void> load() async {
    try {
      final fn = widget.kind == 'service' ? 'publicServices' : 'publicOpportunities';
      final r = jsonMap(await AppScope.of(context).api.fn(fn, {'slug': widget.slug}));
      if (mounted) setState(() => (item = r['item'] == null ? null : jsonMap(r['item']), error = null, _loaded = true));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final it = item;
    Widget body;
    if (error != null) {
      body = Center(child: ErrorState(error!, onRetry: load));
    } else if (!_loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (it == null) {
      body = Center(child: EmptyState(s.t('pp_notFound')));
    } else {
      final isOpp = widget.kind == 'opportunite';
      final closed = isOpp && (it['is_closed'] == true || _past(it['deadline']));
      final features = [for (final e in (it['features'] is List ? it['features'] as List : const [])) '$e'].where((e) => e.trim().isNotEmpty).toList();
      body = ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text('${it['title'] ?? ''}', style: Theme.of(context).textTheme.headlineSmall),
        if (it['summary'] != null) ...[const SizedBox(height: 8), Text('${it['summary']}')],
        if (isOpp) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (it['location'] != null) Chip(label: Text('${it['location']}')),
            if (it['contract'] != null) Chip(label: Text('${it['contract']}')),
            if (it['places'] != null) Chip(label: Text(s.t('pp_places', {'n': '${it['places']}'}))),
            if (it['deadline'] != null) Chip(label: Text(s.t('pp_deadline', {'d': _day(it['deadline'])}))),
          ]),
        ],
        if (it['description'] != null) ...[const SizedBox(height: 16), Text('${it['description']}')],
        if (features.isNotEmpty) ...[
          SectionTitle(s.t('pp_included')),
          for (final f in features) CompactTile(icon: Icons.check, title: f),
        ],
        if (isOpp && it['requirements'] != null) ...[
          SectionTitle(s.t('pp_requirements')),
          Text('${it['requirements']}'),
        ],
        if (!isOpp && it['price_note'] != null) ...[
          const SizedBox(height: 12),
          Card(child: ListTile(leading: const Icon(Icons.payments_outlined), title: Text('${it['price_note']}'))),
        ],
        const SizedBox(height: 16),
        if (closed)
          Card(child: ListTile(leading: const Icon(Icons.lock_clock), title: Text(s.t('pp_closedLong'))))
        else
          _WriteButton(
            sourceType: widget.kind,
            sourceId: '${it['id']}',
            label: s.t(isOpp ? 'pp_apply' : 'pp_ask'),
            title: '${it['title'] ?? ''}',
          ),
        SectionTitle(s.t('pp_direct')),
        ContactChannels(
          mailbox: it['mailbox'] == null ? null : jsonMap(it['mailbox']),
          phone: it['contact_phone'] == null ? null : '${it['contact_phone']}',
        ),
      ]);
    }
    return Scaffold(appBar: AppBar(title: Text(s.t(widget.kind == 'service' ? 'pp_services' : 'pp_opportunities'))), body: body);
  }
}
