// Caisse fiscale des producteurs, étape 1 (0178), et preuve traçable (0179), côté producteur —
// mêmes fonctions du serveur que le site (src/functions/fiscal.functions.ts) :
//  • logo de son entreprise (repris sur les factures et rapports, après le logo CORABEILLE) ;
//  • profil fiscal, pièces, mandat, envoi pour vérification, taux qui le concernent ;
//  • changements sensibles confirmés par le code reçu sur son téléphone (motif « producer ») ;
//  • son journal de preuve (l'équipe y reste anonyme).
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/doc_view.dart';
import '../ui/media_field.dart';
import 'producer_emcf.dart';
import 'account_screen.dart' show askCode;
import 'certified_signature.dart';
import '../theme.dart';

const kRegimes = ['tps', 'reel', 'informel', 'cooperative'];
const _docTypes = {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'};

/// Refus du serveur (codes de fiscal.functions) en clair.
String fiscalErr(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('fx_err_${e.message}')) return s.t('fx_err_${e.message}');
  return errorText(context, e);
}

/// Charge utile du profil : champs vides retirés, pas d'IFU pour le régime sans IFU.
Map<String, dynamic> fiscalPayload({
  required String regime,
  required String legalName,
  String ifu = '',
  String rccm = '',
  String address = '',
  String phone = '',
  String email = '',
  String members = '',
  List<String> documents = const [],
}) {
  final out = <String, dynamic>{'regime': regime, 'legal_name': legalName.trim()};
  void put(String k, String v) {
    if (v.trim().isNotEmpty) out[k] = v.trim();
  }
  if (regime != 'informel') put('ifu', ifu);
  put('rccm', rccm);
  put('address', address);
  put('phone', phone);
  put('email', email);
  final m = int.tryParse(members.trim());
  if (regime == 'cooperative' && m != null) out['members_count'] = m;
  out['documents'] = documents;
  return out;
}

/// Champs changés entre deux états (journal).
List<String> changedKeys(Object? before, Object? after) {
  final a = before is Map ? before : const {};
  final b = after is Map ? after : const {};
  return {...a.keys, ...b.keys}.map((k) => '$k').where((k) => '${a[k]}' != '${b[k]}').toList();
}

Future<void> _snack(BuildContext context, String text) async =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

// ─────────────────────────── Logo ───────────────────────────

class ProducerLogoCard extends StatefulWidget {
  const ProducerLogoCard({super.key, required this.logoUrl, required this.onChanged});
  final String? logoUrl;
  final Future<void> Function() onChanged;
  @override
  State<ProducerLogoCard> createState() => _ProducerLogoCardState();
}

class _ProducerLogoCardState extends State<ProducerLogoCard> {
  bool _busy = false;

  Future<void> _pick() async {
    final api = AppScope.of(context).api;
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final m = await pickMedia(context, allowed: kPublicImageTypes);
      if (m == null || !mounted) return;
      final slot = jsonMap(await api.fn('mediaUploadSlot', {'purpose': 'product', 'type': m.type, 'size': m.bytes.length}));
      final path = await uploadToSlot(api, slot, m);
      if (!mounted) return;
      final ticket = await askCode(context, purpose: 'producer', intro: s.t('fx_codeHint'));
      if (ticket == null || !mounted) return;
      await api.fn('producerLogoSave', {'ticket': ticket, 'path': path});
      if (mounted) await _snack(context, s.t('fx_logoSaved'));
      await widget.onChanged();
    } catch (e) {
      if (mounted) await _snack(context, fiscalErr(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final url = widget.logoUrl ?? '';
    return Card(
      key: const Key('fx-logo-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.m), border: Border.all(color: Colors.black12)),
            clipBehavior: Clip.antiAlias,
            child: url.startsWith('https://')
                ? Image.network(url, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined))
                : const Icon(Icons.add_photo_alternate_outlined, size: 32),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.t('fx_logoTitle'), style: Theme.of(context).textTheme.titleSmall),
              Text(s.t('fx_logoHint')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('fx-logo'),
                onPressed: _busy ? null : _pick,
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload),
                label: Text(s.t(url.isEmpty ? 'fx_logoAdd' : 'fx_logoChange')),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────── Profil fiscal ───────────────────────────

class ProducerFiscalSection extends StatefulWidget {
  const ProducerFiscalSection({super.key});
  @override
  State<ProducerFiscalSection> createState() => _ProducerFiscalSectionState();
}

class _ProducerFiscalSectionState extends State<ProducerFiscalSection> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;
  String _regime = '';
  List<String> _docs = [];
  final _c = {for (final k in ['legal', 'ifu', 'rccm', 'address', 'phone', 'email', 'members', 'sign']) k: TextEditingController()};

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('fiscalHome'));
      final p = jsonMap(d['profile']);
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
        if (p.isNotEmpty) {
          _regime = '${p['regime'] ?? ''}';
          _c['legal']!.text = '${p['legal_name'] ?? ''}';
          _c['ifu']!.text = '${p['ifu'] ?? ''}';
          _c['rccm']!.text = '${p['rccm'] ?? ''}';
          _c['address']!.text = '${p['address'] ?? ''}';
          _c['phone']!.text = '${p['phone'] ?? ''}';
          _c['email']!.text = '${p['email'] ?? ''}';
          _c['members']!.text = p['members_count'] == null ? '' : '${p['members_count']}';
          _docs = [for (final x in (p['documents'] as List? ?? const [])) '$x'];
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function(Api api) action, {String? done}) async {
    final api = AppScope.of(context).api;
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await action(api);
      if (done != null && mounted) await _snack(context, s.t(done));
      await _load();
    } catch (e) {
      if (mounted) await _snack(context, fiscalErr(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _ticket() => askCode(context, purpose: 'producer', intro: S.of(context).t('fx_codeHint'));

  Future<void> _addDoc() async {
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      final m = await pickMedia(context, allowed: _docTypes);
      if (m == null) return;
      final slot = jsonMap(await api.fn('fiscalUploadSlot', {'type': m.type, 'size': m.bytes.length}));
      await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _docs = [..._docs, '${slot['uri']}']);
    } catch (e) {
      if (mounted) await _snack(context, fiscalErr(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDoc(String uri) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('fiscalFileUrl', {'uri': uri}));
      if (mounted) await openDoc(context, '${r['url']}');
    } catch (e) {
      if (mounted) await _snack(context, fiscalErr(context, e));
    }
  }

  Future<void> _save() async {
    final ticket = await _ticket();
    if (ticket == null || !mounted) return;
    final payload = fiscalPayload(
      regime: _regime,
      legalName: _c['legal']!.text,
      ifu: _c['ifu']!.text,
      rccm: _c['rccm']!.text,
      address: _c['address']!.text,
      phone: _c['phone']!.text,
      email: _c['email']!.text,
      members: _c['members']!.text,
      documents: _docs,
    );
    await _run((api) => api.fn('fiscalSaveProfile', {'ticket': ticket, 'profile': payload}), done: 'fx_saved');
  }

  Future<void> _sign(String version) async {
    // Signature électronique Didit, si l'administrateur l'exige (0245).
    if (!await ensureCertifiedSignature(context, 'fiscal_mandate', version) || !mounted) return;
    final ticket = await _ticket();
    if (ticket == null || !mounted) return;
    await _run((api) => api.fn('fiscalSignMandate', {'ticket': ticket, 'signed_name': _c['sign']!.text.trim(), 'version': version}));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) {
      return _error != null ? ErrorState(_error!, onRetry: _load) : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    }
    final p = jsonMap(d['profile']);
    final status = '${p['status'] ?? 'draft'}';
    final locked = status == 'submitted' || status == 'verified';
    final mandate = jsonMap(d['mandate']);
    final scale = jsonList(d['scales']).where((x) => x['regime'] == (p['regime'] ?? _regime)).firstOrNull;
    final taxes = jsonList(d['taxes'] ?? scale?['taxes']);
    Widget field(String k, String label, {TextInputType? type}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        key: Key('fx-$k'),
        controller: _c[k],
        enabled: !locked,
        keyboardType: type,
        onChanged: k == 'legal' ? (_) => setState(() {}) : null,
        decoration: InputDecoration(labelText: s.t(label)),
      ),
    );
    return Column(
      key: const Key('fx-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(s.t('fx_title'), trailing: Chip(key: const Key('fx-status'), label: Text(s.t('fx_st_$status')))),
        Text(s.t('fx_intro')),
        if ('${p['review_note'] ?? ''}'.isNotEmpty)
          Card(color: toneColor(context, Tone.warn), child: ListTile(title: Text(s.t('fx_reviewNote', {'n': '${p['review_note']}'})))),
        if (locked) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(s.t('fx_locked'))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const Key('fx-regime'),
          initialValue: _regime.isEmpty ? null : _regime,
          decoration: InputDecoration(labelText: s.t('fx_regime')),
          items: [for (final r in kRegimes) DropdownMenuItem(value: r, child: Text(s.t('fx_reg_$r')))],
          onChanged: locked ? null : (v) => setState(() => _regime = v ?? ''),
        ),
        const SizedBox(height: 8),
        field('legal', 'fx_legalName'),
        if (_regime != 'informel') field('ifu', 'fx_ifu', type: TextInputType.number),
        if (_regime == 'cooperative') field('members', 'fx_members', type: TextInputType.number),
        field('rccm', 'fx_rccm'),
        field('address', 'fx_address'),
        field('phone', 'fx_phone', type: TextInputType.phone),
        field('email', 'fx_email', type: TextInputType.emailAddress),
        Text(s.t('fx_documents'), style: Theme.of(context).textTheme.labelLarge),
        ListGroup(children: [
          for (var i = 0; i < _docs.length; i++)
            CompactTile(
              icon: Icons.description_outlined,
              title: s.t('fx_doc', {'n': '${i + 1}'}),
              onTap: () => _openDoc(_docs[i]),
              trailing: locked
                  ? null
                  : IconButton(
                      tooltip: s.t('fx_remove'),
                      onPressed: () => setState(() => _docs = [..._docs]..removeAt(i)),
                      icon: const Icon(Icons.close),
                    ),
            ),
          if (!locked)
            CompactTile(key: const Key('fx-adddoc'), icon: Icons.upload_file, title: s.t('fx_addDoc'), onTap: _busy ? null : _addDoc),
        ]),
        if (!locked)
          FilledButton(
            key: const Key('fx-save'),
            onPressed: _busy || _regime.isEmpty || _c['legal']!.text.trim().length < 2 ? null : _save,
            child: Text(s.t('fx_save')),
          ),
        SectionTitle(s.t('fx_taxesTitle')),
        if (taxes.isEmpty) Text(s.t('fx_taxesEmpty')),
        for (final x in taxes) Text('${x['label']} : ${x['pct']} % ${s.t('fx_base_${x['base']}')}'),
        if (d['adjusted'] == true) Text(s.t('fx_adjusted'), style: Theme.of(context).textTheme.bodySmall),
        if (p.isNotEmpty) ...[
          SectionTitle(s.t('fx_mandateTitle')),
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('${mandate['text'] ?? ''}'))),
          if (p['mandate_accepted_at'] != null && p['mandate_version'] == mandate['version'])
            ListTile(
              key: const Key('fx-signed'),
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(s.t('fx_signedOn', {'d': dateTime(context, DateTime.tryParse('${p['mandate_accepted_at']}')), 'n': '${p['mandate_signed_name'] ?? ''}'})),
            )
          else if (!locked) ...[
            TextField(key: const Key('fx-sign'), controller: _c['sign'], onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('fx_signName'))),
            const SizedBox(height: 8),
            FilledButton.tonal(
              key: const Key('fx-sign-ok'),
              onPressed: _busy || _c['sign']!.text.trim().length < 3 ? null : () => _sign('${mandate['version']}'),
              child: Text(s.t('fx_sign')),
            ),
          ],
          if (status == 'draft' || status == 'rejected') ...[
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('fx-submit'),
              onPressed: _busy ? null : () => _run((api) => api.fn('fiscalSubmit'), done: 'fx_submitted'),
              child: Text(s.t('fx_submit')),
            ),
          ],
        ],
        // Factures normalisées (0193) : mandat ou son propre e-MCF.
        const ProducerEmcfCard(),
        SectionTitle(s.t('pf_title')),
        Text(s.t('pf_intro')),
        ProofJournalList(initial: jsonList(d['journal'])),
      ],
    );
  }
}

// ─────────────────────────── Journal de preuve ───────────────────────────

class ProofJournalList extends StatefulWidget {
  const ProofJournalList({super.key, this.initial, this.producerId, this.admin = false});
  final List<Map<String, dynamic>>? initial;
  final String? producerId;
  final bool admin;
  @override
  State<ProofJournalList> createState() => _ProofJournalListState();
}

class _ProofJournalListState extends State<ProofJournalList> {
  List<Map<String, dynamic>>? _rows;
  Object? _error;
  bool _busy = false;

  bool _started = false;

  @override
  void initState() {
    super.initState();
    _rows = widget.initial;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (_rows == null) _more();
    }
  }

  Future<void> _more() async {
    setState(() => _busy = true);
    try {
      final last = (_rows?.isNotEmpty ?? false) ? _rows!.last['seq'] : null;
      final r = jsonMap(await AppScope.of(context).api.fn('proofJournal', {
        'producer_id': ?widget.producerId,
        'before_seq': ?last,
        'limit': 100,
      }));
      if (mounted) setState(() => _rows = [...?_rows, ...jsonList(r['rows'])]);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = _rows;
    if (rows == null) return _error != null ? ErrorState(_error!, onRetry: _more) : const Center(child: CircularProgressIndicator());
    if (rows.isEmpty) return EmptyState(s.t('pf_empty'), icon: Icons.verified_user_outlined);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in rows) _ProofTile(row: r, admin: widget.admin),
      if (rows.length % 100 == 0)
        TextButton(key: const Key('pf-more'), onPressed: _busy ? null : _more, child: Text(s.t('pf_more'))),
    ]);
  }
}

class _ProofTile extends StatelessWidget {
  const _ProofTile({required this.row, required this.admin});
  final Map<String, dynamic> row;
  final bool admin;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ctx = jsonMap(row['context']);
    final action = s.has('pf_a_${row['action']}') ? s.t('pf_a_${row['action']}') : '${row['action']}';
    final table = s.has('pf_t_${row['source_table']}') ? s.t('pf_t_${row['source_table']}') : '';
    final by = admin
        ? '${ctx['role'] ?? (row['actor_id'] == null ? s.t('pf_by_system') : '—')}'
        : s.t('pf_by_${row['by'] ?? 'system'}');
    final keys = row['action'] == 'update' ? changedKeys(row['before'], row['after']).take(8).join(', ') : '';
    return Card(
      key: Key('pf-row-${row['seq']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(table.isEmpty ? action : '$action · $table', style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('n° ${row['seq']}', style: Theme.of(context).textTheme.bodySmall),
          ]),
          Text(
            [
              dateTime(context, DateTime.tryParse('${row['created_at']}')),
              by,
              if (ctx['code'] != null && ctx['code'] != false) s.t('pf_withCode'),
              if (admin && ctx['ip'] != null) '${ctx['ip']}',
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (keys.isNotEmpty) Text(keys, style: Theme.of(context).textTheme.bodySmall),
          Text('${row['hash'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ]),
      ),
    );
  }
}
