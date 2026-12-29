// Fiscalité et preuves des producteurs, côté administration (0178, 0179) — administrateur
// seulement (le serveur refuse tout autre rôle), comme les onglets « Fiscalité » et « Preuves »
// du site : barème par régime (vide tant que l'administration ne l'a pas rempli), vérification
// des profils, ajustement avec justificatif, contrôle de la chaîne, sceaux, journal d'un
// producteur, export du dossier de preuve en PDF (l'export est lui-même tracé).
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../core/proof_pdf.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/doc_view.dart';
import '../ui/reason_dialog.dart';
import 'bee_invoice.dart' show sharePdf;
import 'fees.dart';
import 'producer_fiscal.dart';
import 'producer_emcf.dart';

/// Tests : remplace la fabrication du PDF (polices et logo chargés depuis les ressources).
@visibleForTesting
Future<Uint8List> Function(S s, Map<String, dynamic> data)? debugBuildProofPdf;

/// Lignes du barème prêtes à envoyer (codes en minuscules, virgule décimale acceptée).
List<Map<String, dynamic>> taxPayload(List<Map<String, String>> rows) => [
  for (final r in rows)
    if ((r['code'] ?? '').trim().isNotEmpty && (r['label'] ?? '').trim().isNotEmpty)
      {
        'code': r['code']!.trim().toLowerCase(),
        'label': r['label']!.trim(),
        'pct': num.tryParse((r['pct'] ?? '').trim().replaceAll(',', '.')) ?? -1,
        'base': r['base'] == 'ttc' ? 'ttc' : 'ht',
      },
];

List<Map<String, String>> _rowsOf(Object? taxes) => [
  for (final x in jsonList(taxes)) {'code': '${x['code']}', 'label': '${x['label']}', 'pct': '${x['pct']}', 'base': '${x['base']}'},
];

class _TaxRows extends StatefulWidget {
  const _TaxRows({required this.rows, required this.keyPrefix});
  final List<Map<String, String>> rows;
  final String keyPrefix;
  @override
  State<_TaxRows> createState() => _TaxRowsState();
}

class _TaxRowsState extends State<_TaxRows> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = widget.rows;
    Widget cell(int i, String k, String label, {int flex = 1, TextInputType? type}) => Expanded(
      flex: flex,
      child: TextFormField(
        key: Key('${widget.keyPrefix}-$k-$i'),
        initialValue: rows[i][k],
        keyboardType: type,
        decoration: InputDecoration(labelText: s.t(label), isDense: true),
        onChanged: (v) => rows[i][k] = v,
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++)
        Padding(
          key: ObjectKey(rows[i]),
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            cell(i, 'code', 'fxa_code'),
            const SizedBox(width: 6),
            cell(i, 'label', 'fxa_label', flex: 2),
            const SizedBox(width: 6),
            cell(i, 'pct', 'fxa_pct', type: const TextInputType.numberWithOptions(decimal: true)),
            const SizedBox(width: 6),
            DropdownButton<String>(
              key: Key('${widget.keyPrefix}-base-$i'),
              value: rows[i]['base'] == 'ttc' ? 'ttc' : 'ht',
              items: const [DropdownMenuItem(value: 'ht', child: Text('HT')), DropdownMenuItem(value: 'ttc', child: Text('TTC'))],
              onChanged: (v) => setState(() => rows[i]['base'] = v ?? 'ht'),
            ),
            IconButton(tooltip: s.t('fx_remove'), onPressed: () => setState(() => rows.removeAt(i)), icon: const Icon(Icons.delete_outline)),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: Key('${widget.keyPrefix}-add'),
          onPressed: () => setState(() => rows.add({'code': '', 'label': '', 'pct': '', 'base': 'ht'})),
          icon: const Icon(Icons.add),
          label: Text(s.t('fxa_addTax')),
        ),
      ),
    ]);
  }
}

// ─────────────────────────── Fiscalité ───────────────────────────

class FiscalAdminTab extends StatefulWidget {
  const FiscalAdminTab({super.key});
  @override
  State<FiscalAdminTab> createState() => _FiscalAdminTabState();
}

class _FiscalAdminTabState extends State<FiscalAdminTab> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _busy = false;
  final Map<String, List<Map<String, String>>> _rows = {};
  final Map<String, TextEditingController> _notes = {};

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
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('fiscalBoard'));
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
        for (final sc in jsonList(d['scales'])) {
          final r = '${sc['regime']}';
          _rows[r] = _rowsOf(sc['taxes']);
          (_notes[r] ??= TextEditingController()).text = '${sc['note'] ?? ''}';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> body) async {
    final api = AppScope.of(context).api;
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await api.fn(fn, body);
      messenger.showSnackBar(SnackBar(content: Text(s.t('fxa_done'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(Map<String, dynamic> p, String decision) async {
    final s = S.of(context);
    String? note;
    if (decision != 'verify') {
      note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(title: s.t('fxa_$decision'), label: s.t('fxa_reasonPrompt'), keyPrefix: 'fxa-$decision'),
      );
      if (note == null || note.trim().length < 10 || !mounted) return;
    }
    await _run('fiscalReview', {'producer_id': p['producer_id'], 'decision': decision, 'note': ?note?.trim()});
  }

  Future<void> _view(String uri) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('fiscalFileUrl', {'uri': uri}));
      if (mounted) await openDoc(context, '${r['url']}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return _error != null ? ListView(children: [ErrorState(_error!, onRetry: _load)]) : const Center(child: CircularProgressIndicator());
    final profiles = jsonList(d['profiles']);
    return ListView(
      key: const Key('fxa-tab'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
      children: [
        SectionTitle(s.t('fxa_scales')),
        Text(s.t('fxa_scalesHint')),
        AdaptiveCards(children: [
          for (final r in kRegimes)
            Card(
              key: Key('fxa-scale-$r'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(s.t('fx_reg_$r'), style: Theme.of(context).textTheme.titleSmall),
                  _TaxRows(rows: _rows[r] ??= [], keyPrefix: 'fxa-$r'),
                  TextField(controller: _notes[r] ??= TextEditingController(), decoration: InputDecoration(labelText: s.t('fxa_note'))),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: Key('fxa-save-$r'),
                    onPressed: _busy
                        ? null
                        : () => _run('fiscalScaleSave', {
                            'regime': r,
                            'taxes': taxPayload(_rows[r]!),
                            if (_notes[r]!.text.trim().isNotEmpty) 'note': _notes[r]!.text.trim(),
                          }),
                    child: Text(s.t('fxa_saveScale')),
                  ),
                ]),
              ),
            ),
        ]),
        SectionTitle(s.t('fxa_profiles')),
        if (profiles.isEmpty) EmptyState(s.t('fxa_none')),
        for (final p in profiles)
          Card(
            key: Key('fxa-prof-${p['producer_id']}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${p['legal_name']}', style: Theme.of(context).textTheme.titleSmall)),
                  Chip(label: Text(s.t('fx_st_${p['status']}'))),
                ]),
                Text([
                  '${jsonMap(p['producer'])['display_name'] ?? '—'}',
                  s.t('fx_reg_${p['regime']}'),
                  if (p['ifu'] != null) 'IFU ${p['ifu']}',
                ].join(' · ')),
                Text(p['mandate_accepted_at'] != null
                    ? s.t('fx_signedOn', {'d': dateTime(context, DateTime.tryParse('${p['mandate_accepted_at']}')), 'n': '${p['mandate_signed_name'] ?? ''}'})
                    : s.t('fxa_noMandate')),
                Wrap(spacing: 4, children: [
                  for (final (i, uri) in [for (final u in (p['documents'] as List? ?? const [])) '$u'].indexed)
                    ActionChip(label: Text(s.t('fx_doc', {'n': '${i + 1}'})), onPressed: () => _view(uri)),
                ]),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (p['status'] == 'submitted') ...[
                    FilledButton(key: Key('fxa-verify-${p['producer_id']}'), onPressed: _busy ? null : () => _decide(p, 'verify'), child: Text(s.t('fxa_verify'))),
                    OutlinedButton(onPressed: _busy ? null : () => _decide(p, 'reject'), child: Text(s.t('fxa_reject'))),
                  ],
                  if (p['status'] == 'verified')
                    OutlinedButton(onPressed: _busy ? null : () => _decide(p, 'reopen'), child: Text(s.t('fxa_reopen'))),
                  TextButton(
                    key: Key('fxa-override-${p['producer_id']}'),
                    onPressed: () async {
                      await showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => _OverrideSheet(profile: p));
                      if (mounted) await _load();
                    },
                    child: Text(s.t('fxa_override')),
                  ),
                ]),
              ]),
            ),
          ),
        // e-MCF des producteurs (0193) : option de chacun ; retour au mandat par l'administration.
        const EmcfProducersAdmin(),
        const FeesAdminSection(),
      ],
    );
  }
}

class _OverrideSheet extends StatefulWidget {
  const _OverrideSheet({required this.profile});
  final Map<String, dynamic> profile;
  @override
  State<_OverrideSheet> createState() => _OverrideSheetState();
}

class _OverrideSheetState extends State<_OverrideSheet> {
  late final List<Map<String, String>> _rows = _rowsOf(widget.profile['override_taxes']);
  final _reason = TextEditingController();
  String? _doc;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _attach() async {
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'});
      if (m == null) return;
      final slot = jsonMap(await api.fn('fiscalUploadSlot', {'type': m.type, 'size': m.bytes.length}));
      await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _doc = '${slot['uri']}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send({required bool remove}) async {
    final api = AppScope.of(context).api;
    final s = S.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await api.fn('fiscalOverride', {
        'producer_id': widget.profile['producer_id'],
        'taxes': remove ? null : taxPayload(_rows),
        'reason': _reason.text.trim(),
        if (!remove && _doc != null) 'document': _doc,
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('fxa_done'))));
      nav.pop();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = _reason.text.trim().length >= 10;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(s.t('fxa_override'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('fxa_overrideHint')),
          _TaxRows(rows: _rows, keyPrefix: 'ovr'),
          TextField(key: const Key('ovr-reason'), controller: _reason, minLines: 2, maxLines: 4, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('fxa_reason'))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(key: const Key('ovr-attach'), onPressed: _busy ? null : _attach, icon: const Icon(Icons.attach_file), label: Text(s.t(_doc == null ? 'fxa_attach' : 'fxa_attached'))),
            FilledButton(key: const Key('ovr-apply'), onPressed: _busy || _doc == null || !ok ? null : () => _send(remove: false), child: Text(s.t('fxa_apply'))),
            if (widget.profile['override_taxes'] != null)
              OutlinedButton(onPressed: _busy || !ok ? null : () => _send(remove: true), child: Text(s.t('fxa_removeOverride'))),
          ]),
        ]),
      ),
    );
  }
}

// ─────────────────────────── Preuves ───────────────────────────

class ProofAdminTab extends StatefulWidget {
  const ProofAdminTab({super.key, required this.profiles});
  final List<Map<String, dynamic>> profiles;
  @override
  State<ProofAdminTab> createState() => _ProofAdminTabState();
}

class _ProofAdminTabState extends State<ProofAdminTab> {
  Map<String, dynamic>? _d;
  Object? _error;
  String? _producer;
  bool _busy = false;

  bool _started = false;

  @override
  void initState() {
    super.initState();
    _producer = widget.profiles.isEmpty ? null : '${widget.profiles.first['user_id']}';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('proofCheck'));
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _export() async {
    final api = AppScope.of(context).api;
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final d = jsonMap(await api.fn('proofExport', {'producer_id': _producer}));
      final bytes = debugBuildProofPdf != null ? await debugBuildProofPdf!(s, d) : await buildProofPdf(s, d);
      final name = proofSections(s, d).name.replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-').toLowerCase();
      await sharePdf(bytes, 'dossier-preuve-$name.pdf');
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(fiscalErr(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return _error != null ? ListView(children: [ErrorState(_error!, onRetry: _load)]) : const Center(child: CircularProgressIndicator());
    final chain = jsonMap(d['chain']);
    final ok = chain['ok'] == true;
    final ctxOk = d['context_reaches_database'] == true;
    final seals = jsonList(d['seals']);
    return ListView(
      key: const Key('pfa-tab'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
      children: [
        Card(
          color: toneColor(context, ok ? Tone.ok : Tone.bad),
          child: ListTile(
            key: const Key('pfa-chain'),
            leading: Icon(ok ? Icons.verified_user_outlined : Icons.warning_amber_outlined),
            title: Text(ok
                ? s.t('pfa_chainOk', {'n': '${chain['checked'] ?? 0}'})
                : s.t('pfa_chainBroken', {'n': '${chain['broken_at'] ?? '?'}', 'r': '${chain['reason'] ?? '?'}'})),
          ),
        ),
        Card(
          color: toneColor(context, ctxOk ? Tone.ok : Tone.warn),
          child: ListTile(
            key: const Key('pfa-ctx'),
            title: Text(s.t(ctxOk ? 'pfa_ctxOk' : 'pfa_ctxKo')),
            subtitle: jsonMap(d['certified'])['certified_enabled'] == true ? null : Text(s.t('pfa_certifiedOff')),
          ),
        ),
        SectionTitle(s.t('pfa_seals')),
        if (seals.isEmpty) Text(s.t('pfa_noSeal')),
        ListGroup(children: [
          for (final x in seals)
            CompactTile(
              icon: x['chain_ok'] == true ? Icons.lock_outline : Icons.warning_amber_outlined,
              title: '${x['day']} · n° ${x['last_seq']}',
              subtitle: '${x['seal_hash']}',
              trailing: Text(s.t(x['sent_at'] != null ? 'pfa_sealSent' : 'pfa_sealPending')),
            ),
        ]),
        SectionTitle(s.t('pfa_journal')),
        if (widget.profiles.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('pfa-producer'),
            initialValue: _producer,
            decoration: InputDecoration(labelText: s.t('pfa_choose')),
            items: [
              for (final p in widget.profiles)
                DropdownMenuItem(value: '${p['user_id']}', child: Text('${p['display_name'] ?? p['farm_name'] ?? p['user_id']}')),
            ],
            onChanged: (v) => setState(() => _producer = v),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('pfa-export'),
            onPressed: _busy || _producer == null ? null : _export,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(s.t('pfa_export')),
          ),
          const SizedBox(height: 8),
          if (_producer != null) ProofJournalList(key: ValueKey(_producer), producerId: _producer, admin: true),
        ],
      ],
    );
  }
}
