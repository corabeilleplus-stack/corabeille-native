// La Bourse CORABEILLE dans l'application native (27/12/2026) : mêmes fonctions du serveur que le site
// (src/functions/bourse.functions.ts du site), jamais de page web.
//  • BourseScreen        : page publique (offres ouvertes, marché des parts, fonds de garantie, règlement).
//  • BourseOfferScreen   : fiche d'une offre, avertissement obligatoire, souscription (code + règlement + paiement).
//  • MyBourseScreen      : « Ma bourse » (proposer un espace, signer son contrat, parts, dividendes, ventes).
//  • BourseMarketsSection: rubrique « Marchés » du Fil.
// Chaque engagement demande un code envoyé au numéro vérifié et l'accord au règlement (case jamais cochée
// d'avance) ; le serveur relit tout (rôles, interrupteurs, montants) et enregistre l'accord avec sa version.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/legal.dart';
import '../ui/mobile_money.dart';
import 'certified_signature.dart';
import '../theme.dart';

const _kExt = {'application/pdf': 'pdf', 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp'};

String _st(S s, String status) => s.has('bo_s_$status') ? s.t('bo_s_$status') : status;
String _kind(S s, String kind) => s.has('bo_k_$kind') ? s.t('bo_k_$kind') : kind;
DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v');

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Envoie une pièce au dépôt privé de la Bourse ; rend sa référence `bourse-docs/<compte>/<nom>`.
Future<String?> pickBourseDoc(BuildContext context) async {
  final api = AppScope.of(context).api;
  final m = await pickMedia(context, allowed: _kExt.keys.toSet());
  if (m == null) return null;
  final ext = _kExt[m.type];
  if (ext == null) return null;
  final slot = jsonMap(await api.fn('bourseDocUpload', {'ext': ext, 'size': m.bytes.length}));
  await uploadToSlot(api, slot, m);
  return '${slot['ref']}';
}

/// Code de confirmation (motif « bourse ») + accord au règlement. Rend les champs à joindre à l'appel, ou null.
Future<Map<String, dynamic>?> confirmBourse(BuildContext context) =>
    showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _CodeDialog());

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();
  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  String? _sentTo;
  bool _rules = false;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('bourseCodeSend', {}));
      if (mounted) setState(() => _sentTo = '${r['to'] ?? ''}');
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('bo_code_title')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_sentTo == null ? s.t('bo_code_text') : s.t('bo_code_sent', {'to': _sentTo!})),
          if (_sentTo != null) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('bo-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: InputDecoration(labelText: s.t('bo_code_label')),
              onChanged: (_) => setState(() {}),
            ),
            LegalConsentBox(documents: const ['bourse'], value: _rules, onChanged: (v) => setState(() => _rules = v)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        if (_sentTo == null)
          FilledButton(key: const Key('bo-code-send'), onPressed: _busy ? null : _send, child: Text(s.t('bo_code_send')))
        else
          FilledButton(
            key: const Key('bo-code-ok'),
            onPressed: !_rules || !RegExp(r'^\d{6}$').hasMatch(_code.text)
                ? null
                : () => Navigator.pop(context, {'code': _code.text, 'accept_rules': true, 'channel': 'native'}),
            child: Text(s.t('bo_code_confirm')),
          ),
      ],
    );
  }
}

// ── Page publique ─────────────────────────────────────────────────────────────────────────────────────────
class BourseScreen extends StatefulWidget {
  const BourseScreen({super.key});
  @override
  State<BourseScreen> createState() => _BourseScreenState();
}

class _BourseScreenState extends State<BourseScreen> {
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
      final r = jsonMap(await AppScope.of(context).api.fn('bourseOverview', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final offers = jsonList(d?['offers']);
    final market = jsonList(d?['market']);
    final titleOf = {for (final o in offers) '${o['id']}': '${o['title']}'};
    final st = jsonMap(d?['settings']);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bo_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
                Text(s.t('bo_lead'), style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 12),
                KpiGrid(items: [
                  Kpi(id: 'spaces', label: s.t('bo_spacesUnder'), value: '${asInt(d['spaces_under_contract'])}', icon: Icons.landscape_outlined),
                  Kpi(id: 'guarantee', label: s.t('bo_guarantee'), value: fcfa(context, asInt(d['guarantee'])), icon: Icons.shield_outlined),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    key: const Key('bo-host'),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: Text(s.t('bo_doorHost')),
                    onPressed: () => context.push('/ma-bourse'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('bo-rules'),
                    icon: const Icon(Icons.gavel_outlined),
                    label: Text(s.t('bo_rules')),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalDocScreen(doc: 'bourse'))),
                  ),
                ]),
                if (st['subscriptions_open'] != true) ...[
                  const SizedBox(height: 8),
                  Text(s.t('bo_stagesClosed'), style: Theme.of(context).textTheme.bodySmall),
                ],
                SectionTitle(s.t('bo_offers')),
                if (offers.isEmpty) EmptyState(s.t('bo_noOffer'), icon: Icons.hive_outlined),
                if (offers.isNotEmpty)
                  ListGroup(children: [
                    for (final o in offers)
                      CompactTile(
                        key: Key('bo-offer-${o['id']}'),
                        icon: Icons.hive_outlined,
                        title: '${o['title']}',
                        subtitle: [
                          _kind(s, '${o['kind']}'),
                          s.t('bo_partPrice', {'p': fcfa(context, asInt(o['part_price_xof']))}),
                          if (o['status'] == 'published') s.t('bo_left', {'n': '${asInt(o['left'])}', 't': '${asInt(o['total_parts'])}'}) else _st(s, '${o['status']}'),
                        ].join(' · '),
                        onTap: () => context.push('/bourse/offre/${o['id']}'),
                      ),
                  ]),
                SectionTitle(s.t('bo_market')),
                if (market.isEmpty) EmptyState(s.t('bo_noMarket'), icon: Icons.swap_horiz),
                if (market.isNotEmpty)
                  ListGroup(children: [
                    for (final l in market)
                      CompactTile(
                        key: Key('bo-l-${l['id']}'),
                        icon: Icons.swap_horiz,
                        title: titleOf['${l['offer_id']}'] ?? s.t('bo_title'),
                        subtitle: s.t('bo_listingLine', {
                          'n': '${asInt(l['parts'])}',
                          'p': fcfa(context, asInt(l['price_xof'])),
                          'u': fcfa(context, asInt(l['unit_xof'])),
                        }),
                        onTap: st['resale_open'] == true ? () => context.push('/ma-bourse?acheter=${l['id']}') : null,
                      ),
                  ]),
                const SizedBox(height: 16),
                Text(s.t('bo_risk'), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
    );
  }
}

// ── Fiche d'une offre ─────────────────────────────────────────────────────────────────────────────────────
class BourseOfferScreen extends StatefulWidget {
  const BourseOfferScreen({super.key, required this.id});
  final String id;
  @override
  State<BourseOfferScreen> createState() => _BourseOfferScreenState();
}

class _BourseOfferScreenState extends State<BourseOfferScreen> {
  Map<String, dynamic>? _o;
  Map<String, dynamic> _settings = const {};
  Object? _error;
  bool _started = false;
  int _parts = 1;
  bool _sheet = false;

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
      final o = jsonMap(await api.fn('bourseOffer', {'id': widget.id}));
      final ov = jsonMap(await api.fn('bourseOverview', {}));
      if (mounted) setState(() => (_o = o, _settings = jsonMap(ov['settings']), _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _subscribe() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final k = await confirmBourse(context);
    if (k == null || !mounted) return;
    try {
      final r = jsonMap(await api.fn('bourseSubscribe', {'offer_id': widget.id, 'parts': _parts, 'accept_info_sheet': true, ...k}));
      if (!mounted) return;
      final id = '${r['payment_context']}';
      final ok = await payWithMobileMoney(
        context,
        amount: asInt(r['to_pay_xof']),
        partnerId: id,
        description: s.t('bo_payFor', {'t': '${_o?['title'] ?? ''}'}),
        confirm: (deposit) async {
          await api.fn('bourseConfirmPayment', {'kind': 'subscription', 'id': id, 'reference': deposit});
        },
      );
      if (!mounted) return;
      _snack(context, s.t(ok == true ? 'bo_paid' : 'bo_reserved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Widget _row(String label, String? value) => value == null || value.isEmpty || value == 'null'
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
            Expanded(child: Text(value, textAlign: TextAlign.end)),
          ]),
        );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final o = _o;
    final open = o != null && o['status'] == 'published' && _settings['subscriptions_open'] == true;
    final price = asInt(o?['part_price_xof']);
    final fee = (_parts * price * ((o?['entry_fee_pct'] as num?) ?? 0) / 100).floor();
    final docs = jsonList(o?['documents']).where((x) => x['url'] != null).toList();
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bo_offer'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : o == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
              Text('${o['title']}', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text('${_kind(s, '${o['kind']}')} · ${_st(s, '${o['status']}')}'),
              const SizedBox(height: 12),
              Container(
                key: const Key('bo-warning'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Status.warning(context)),
                  borderRadius: BorderRadius.circular(Radii.m),
                ),
                child: Text(s.t('bo_warning'), style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              if ('${o['description'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 12), Text('${o['description']}')],
              for (final p in jsonList(o['photos']).where((x) => x['url'] != null))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: ClipRRect(borderRadius: BorderRadius.circular(Radii.m), child: NetImage('${p['url']}')),
                ),
              Card(
                margin: const EdgeInsets.only(top: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    _row(s.t('bo_f_price'), fcfa(context, price)),
                    if (o['status'] == 'published') _row(s.t('bo_f_parts'), s.t('bo_left', {'n': '${asInt(o['left'])}', 't': '${asInt(o['total_parts'])}'})),
                    _row(s.t('bo_f_duration'), s.t('bo_months', {'n': '${o['duration_months']}'})),
                    _row(s.t('bo_f_starts'), dateTime(context, _date(o['starts_on']), time: false)),
                    _row(s.t('bo_f_until'), dateTime(context, _date(o['subscribe_until']), time: false)),
                    _row(s.t('bo_f_share'), '${o['investor_profit_pct']} %'),
                    _row(s.t('bo_f_fee'), '${o['entry_fee_pct']} %'),
                    _row(s.t('bo_f_guarantee'), '${o['guarantee_entry_pct']} % · ${o['guarantee_profit_pct']} %'),
                    _row(s.t('bo_f_period'), s.t('bo_months', {'n': '${o['fiscal_period_months']}'})),
                    _row(s.t('bo_f_resale'), o['resale_mode'] == 'banded' ? s.t('bo_resaleBanded', {'p': '${o['resale_band_pct']}'}) : o['resale_mode'] == 'free' ? s.t('bo_resaleFree') : null),
                    _row(s.t('bo_f_cap'), o['max_parts_per_person'] == null ? null : '${o['max_parts_per_person']}'),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Text(s.t('bo_risk'), style: Theme.of(context).textTheme.bodySmall),
              if ('${o['info_sheet'] ?? ''}'.isNotEmpty) ...[
                SectionTitle(s.t('bo_infoSheet')),
                Card(child: Padding(padding: const EdgeInsets.all(16), child: Text('${o['info_sheet']}'))),
              ],
              if (docs.isNotEmpty) ...[
                SectionTitle(s.t('bo_documents')),
                for (final x in docs) CompactTile(icon: Icons.description_outlined, title: '${x['ref']}'.split('/').last),
              ],
              SectionTitle(s.t('bo_subscribe')),
              if (!open)
                Text(s.t(o['status'] == 'published' ? 'bo_subClosed' : 'bo_offerClosed'))
              else ...[
                Row(children: [
                  IconButton(tooltip: s.t('a11y_less'), onPressed: _parts > 1 ? () => setState(() => _parts--) : null, icon: const Icon(Icons.remove)),
                  Text(s.t('bo_nParts', {'n': '$_parts'}), key: const Key('bo-parts')),
                  IconButton(
                    tooltip: s.t('a11y_more'),
                    onPressed: _parts < asInt(o['left']) ? () => setState(() => _parts++) : null,
                    icon: const Icon(Icons.add),
                  ),
                ]),
                Text(s.t('bo_total', {'a': fcfa(context, _parts * price), 'f': fcfa(context, fee), 't': fcfa(context, _parts * price + fee)})),
                CheckboxListTile(
                  key: const Key('bo-sheet'),
                  contentPadding: EdgeInsets.zero,
                  value: _sheet,
                  onChanged: (v) => setState(() => _sheet = v == true),
                  title: Text(s.t('bo_acceptSheet')),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                FilledButton(key: const Key('bo-subscribe'), onPressed: _sheet ? _subscribe : null, child: Text(s.t('bo_subscribeBtn'))),
              ],
            ]),
    );
  }
}

// ── Ma bourse ─────────────────────────────────────────────────────────────────────────────────────────────
class MyBourseScreen extends StatefulWidget {
  const MyBourseScreen({super.key, this.buyListing});

  /// Annonce du marché à acheter (lien « Acheter » de la page publique).
  final String? buyListing;
  @override
  State<MyBourseScreen> createState() => _MyBourseScreenState();
}

class _MyBourseScreenState extends State<MyBourseScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load().then((_) {
        if (widget.buyListing != null && mounted) unawaited(_buy(widget.buyListing!));
      }));
    }
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('bourseMine', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String name, Map<String, dynamic> data, {bool code = false, String? done}) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    Map<String, dynamic> extra = const {};
    if (code) {
      final k = await confirmBourse(context);
      if (k == null || !mounted) return;
      extra = k;
    }
    try {
      await api.fn(name, {...data, ...extra});
      if (mounted) _snack(context, s.t(done ?? 'bo_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _buy(String listingId) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final k = await confirmBourse(context);
    if (k == null || !mounted) return;
    try {
      final r = jsonMap(await api.fn('bourseTradeOpen', {'listing_id': listingId, ...k}));
      if (!mounted) return;
      final id = '${r['payment_context']}';
      final ok = await payWithMobileMoney(
        context,
        amount: asInt(r['to_pay_xof']),
        partnerId: id,
        description: s.t('bo_buyFor'),
        confirm: (deposit) async {
          await api.fn('bourseConfirmPayment', {'kind': 'trade', 'id': id, 'reference': deposit});
        },
      );
      if (mounted && ok == true) _snack(context, s.t('bo_bought'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _propose() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const _ProposeSpace()));
    if (ok == true) await _load();
  }

  Future<void> _sell(Map<String, dynamic> h) async {
    final s = S.of(context);
    final parts = TextEditingController(text: '${h['parts']}');
    final price = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('bo_sell')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(key: const Key('bo-sell-parts'), controller: parts, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('bo_f_parts'))),
          TextField(key: const Key('bo-sell-price'), controller: price, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('bo_sellPrice'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.t('bo_sell'))),
        ],
      ),
    );
    final n = int.tryParse(parts.text.trim()) ?? 0;
    final p = int.tryParse(price.text.trim()) ?? 0;
    parts.dispose();
    price.dispose();
    if (go != true || n < 1 || p < 1 || !mounted) return;
    await _act('bourseListingOpen', {'holding_id': h['id'], 'parts': n, 'price_xof': p}, code: true, done: 'bo_listed');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final offerOf = {for (final o in jsonList(d?['offers'])) '${o['id']}': o};
    final spaceOf = {for (final x in jsonList(d?['spaces'])) '${x['id']}': x};
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bo_mine'))),
      floatingActionButton: d == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('bo-propose'),
              onPressed: _propose,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(s.t('bo_propose')),
            ),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                Card(
                  child: ListTile(
                    key: const Key('bo-verified'),
                    leading: Icon(d['verified'] == null ? Icons.badge_outlined : Icons.verified_outlined),
                    title: Text(s.t(d['verified'] == null ? 'bo_unverified' : 'bo_verified')),
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.storefront_outlined),
                  label: Text(s.t('bo_seeOffers')),
                  onPressed: () => context.push('/bourse'),
                ),
                SectionTitle(s.t('bo_spaces')),
                if (jsonList(d['spaces']).isEmpty) EmptyState(s.t('bo_noSpace'), icon: Icons.landscape_outlined),
                for (final x in jsonList(d['spaces']))
                  CompactTile(
                    key: Key('bo-space-${x['id']}'),
                    icon: Icons.landscape_outlined,
                    title: '${x['title']}',
                    subtitle: [
                      '${x['city'] ?? ''}',
                      _st(s, '${x['status']}'),
                      if (x['visit_at'] != null) s.t('bo_visitAt', {'d': dateTime(context, _date(x['visit_at']))}),
                      if ('${x['review_note'] ?? ''}'.isNotEmpty) '${x['review_note']}',
                    ].where((e) => e.isNotEmpty).join(' · '),
                    trailing: ['proposed', 'visit_planned'].contains(x['status'])
                        ? TextButton(onPressed: () => _act('bourseSpaceWithdraw', {'id': x['id']}), child: Text(s.t('bo_withdraw')))
                        : null,
                  ),
                if (jsonList(d['contracts']).isNotEmpty) SectionTitle(s.t('bo_contracts')),
                for (final c in jsonList(d['contracts']))
                  CompactTile(
                    key: Key('bo-c-${c['id']}'),
                    icon: Icons.handshake_outlined,
                    title: '${spaceOf['${c['space_id']}']?['title'] ?? ''}',
                    subtitle: [
                      s.t('bo_contractLine', {'h': '${c['hives_max']}', 'p': '${c['harvest_pct']}'}),
                      '${dateTime(context, _date(c['starts_on']), time: false)} → ${dateTime(context, _date(c['ends_on']), time: false)}',
                      _st(s, '${c['status']}'),
                      if ('${c['terms'] ?? ''}'.isNotEmpty) '${c['terms']}',
                    ].join(' · '),
                    trailing: c['status'] == 'sent' && c['owner_signed_at'] == null
                        ? FilledButton(
                            key: Key('bo-sign-${c['id']}'),
                            onPressed: () async {
                              // Signature électronique Didit, si l'administrateur l'exige (0245).
                              if (!await ensureCertifiedSignature(context, 'bourse_contract', '${c['id']}')) return;
                              await _act('bourseContractSign', {'id': c['id']}, code: true, done: 'bo_signed');
                            },
                            child: Text(s.t('bo_sign')),
                          )
                        : null,
                  ),
                if (jsonList(d['shares']).isNotEmpty) SectionTitle(s.t('bo_harvestShares')),
                for (final x in jsonList(d['shares']))
                  CompactTile(
                    icon: Icons.scale_outlined,
                    title: s.t('bo_shareKg', {'kg': '${x['share_kg']}'}),
                    subtitle: [
                      x['payout_choice'] == 'money' ? fcfa(context, asInt(x['amount_xof'])) : s.t('bo_products'),
                      _st(s, '${x['status']}'),
                    ].join(' · '),
                  ),
                SectionTitle(s.t('bo_holdings')),
                if (jsonList(d['holdings']).where((h) => h['active'] == true).isEmpty) EmptyState(s.t('bo_noHolding'), icon: Icons.pie_chart_outline),
                for (final h in jsonList(d['holdings']).where((h) => h['active'] == true))
                  CompactTile(
                    key: Key('bo-h-${h['id']}'),
                    icon: Icons.pie_chart_outline,
                    title: '${offerOf['${h['offer_id']}']?['title'] ?? ''}',
                    subtitle: [
                      s.t('bo_nParts', {'n': '${h['parts']}'}),
                      '${h['certificate_code']}',
                      h['payout_choice'] == 'money' ? s.t('bo_money') : s.t('bo_products'),
                    ].join(' · '),
                    trailing: PopupMenuButton<String>(
                      key: Key('bo-h-menu-${h['id']}'),
                      onSelected: (v) => v == 'sell'
                          ? _sell(h)
                          : _act('bourseHoldingChoice', {'id': h['id'], 'choice': v}),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'products', child: Text(s.t('bo_wantProducts'))),
                        PopupMenuItem(value: 'money', child: Text(s.t('bo_wantMoney'))),
                        PopupMenuItem(value: 'sell', child: Text(s.t('bo_sell'))),
                      ],
                    ),
                  ),
                if (jsonList(d['lines']).isNotEmpty) SectionTitle(s.t('bo_dividends')),
                for (final l in jsonList(d['lines']))
                  CompactTile(
                    icon: Icons.payments_outlined,
                    title: fcfa(context, asInt(l['amount_xof'])),
                    subtitle: [s.t('bo_days', {'n': '${l['days_held']}'}), _st(s, '${l['status']}')].join(' · '),
                  ),
                if (jsonList(d['listings']).isNotEmpty) SectionTitle(s.t('bo_myListings')),
                for (final l in jsonList(d['listings']))
                  CompactTile(
                    icon: Icons.sell_outlined,
                    title: s.t('bo_listingMine', {'n': '${l['parts']}', 'p': fcfa(context, asInt(l['price_xof']))}),
                    subtitle: _st(s, '${l['status']}'),
                    trailing: l['status'] == 'open'
                        ? TextButton(onPressed: () => _act('bourseListingWithdraw', {'id': l['id']}), child: Text(s.t('bo_withdraw')))
                        : null,
                  ),
                if (jsonList(d['subscriptions']).isNotEmpty) SectionTitle(s.t('bo_subscriptions')),
                for (final x in jsonList(d['subscriptions']))
                  CompactTile(
                    icon: Icons.receipt_outlined,
                    title: '${offerOf['${x['offer_id']}']?['title'] ?? ''}',
                    subtitle: [
                      s.t('bo_nParts', {'n': '${x['parts']}'}),
                      fcfa(context, asInt(x['amount_xof']) + asInt(x['fee_xof'])),
                      _st(s, '${x['status']}'),
                    ].join(' · '),
                  ),
              ]),
            ),
    );
  }
}

class _ProposeSpace extends StatefulWidget {
  const _ProposeSpace();
  @override
  State<_ProposeSpace> createState() => _ProposeSpaceState();
}

class _ProposeSpaceState extends State<_ProposeSpace> {
  final _title = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _surface = TextEditingController();
  final _use = TextEditingController();
  final _around = TextEditingController();
  final _photos = <String>[];
  final _docs = <String>[];
  String _payout = 'products';
  bool _rules = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_title, _address, _city, _surface, _use, _around]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add(List<String> into) async {
    try {
      final r = await pickBourseDoc(context);
      if (r != null && mounted) setState(() => into.add(r));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  bool get _ready =>
      _title.text.trim().length >= 3 && _address.text.trim().length >= 3 && _city.text.trim().length >= 2 && _docs.isNotEmpty && _rules;

  Future<void> _send() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('bourseSpacePropose', {
        'holder_kind': 'person',
        'title': _title.text.trim(),
        'address': _address.text.trim(),
        'city': _city.text.trim(),
        if (int.tryParse(_surface.text.trim()) != null) 'surface_m2': int.parse(_surface.text.trim()),
        if (_use.text.trim().isNotEmpty) 'current_use': _use.text.trim(),
        if (_around.text.trim().isNotEmpty) 'surroundings': _around.text.trim(),
        'photos': _photos,
        'documents': _docs,
        'payout_choice': _payout,
        'accept_rules': true,
        'channel': 'native',
      });
      if (!mounted) return;
      _snack(context, s.t('bo_proposed'));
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
    Widget field(TextEditingController c, String label, {String? key, TextInputType? type, int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: key == null ? null : Key(key),
        controller: c,
        keyboardType: type,
        maxLines: lines,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        onChanged: (_) => setState(() {}),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bo_propose'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(s.t('bo_proposeHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        field(_title, s.t('bo_p_title'), key: 'bo-p-title'),
        field(_address, s.t('bo_p_address'), key: 'bo-p-address'),
        field(_city, s.t('bo_p_city'), key: 'bo-p-city'),
        field(_surface, s.t('bo_p_surface'), type: TextInputType.number),
        field(_use, s.t('bo_p_use'), lines: 2),
        field(_around, s.t('bo_p_around'), lines: 2),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'products', label: Text(s.t('bo_products'))),
            ButtonSegment(value: 'money', label: Text(s.t('bo_money'))),
          ],
          selected: {_payout},
          onSelectionChanged: (v) => setState(() => _payout = v.first),
        ),
        const SizedBox(height: 12),
        CompactTile(
          key: const Key('bo-p-docs'),
          icon: Icons.attach_file,
          title: s.t('bo_p_docs', {'n': '${_docs.length}'}),
          onTap: () => _add(_docs),
        ),
        CompactTile(
          icon: Icons.photo_camera_outlined,
          title: s.t('bo_p_photos', {'n': '${_photos.length}'}),
          onTap: () => _add(_photos),
        ),
        LegalConsentBox(documents: const ['bourse'], value: _rules, onChanged: (v) => setState(() => _rules = v)),
        FilledButton(key: const Key('bo-p-send'), onPressed: _busy || !_ready ? null : _send, child: Text(s.t('bo_p_send'))),
      ]),
    );
  }
}

// ── Rubrique « Marchés » du Fil ───────────────────────────────────────────────────────────────────────────
class BourseMarketsSection extends StatefulWidget {
  const BourseMarketsSection({super.key});
  @override
  State<BourseMarketsSection> createState() => _BourseMarketsSectionState();
}

class _BourseMarketsSectionState extends State<BourseMarketsSection> {
  Map<String, dynamic>? _d;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final r = jsonMap(await AppScope.of(context).api.fn('bourseOverview', {}));
          if (mounted) setState(() => _d = r);
        } catch (_) {
          // Le Fil reste utilisable sans la Bourse.
        }
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final offers = jsonList(_d?['offers']).where((o) => o['status'] == 'published').toList();
    final resale = jsonList(_d?['market']).fold<int>(0, (n, l) => n + asInt(l['parts']));
    if (offers.isEmpty && resale == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle(s.t('bo_markets'), trailing: TextButton(onPressed: () => context.push('/bourse'), child: Text(s.t('bo_seeAll')))),
        ListGroup(children: [
          for (final o in offers.take(5))
            CompactTile(
              key: Key('feed-market-${o['id']}'),
              icon: Icons.show_chart,
              title: '${o['title']}',
              subtitle: s.t('bo_marketText', {'p': fcfa(context, asInt(o['part_price_xof'])), 'n': '${asInt(o['left'])}'}),
              onTap: () => context.push('/bourse/offre/${o['id']}'),
            ),
          if (resale > 0)
            CompactTile(
              key: const Key('feed-market-resale'),
              icon: Icons.swap_horiz,
              title: s.t('bo_market'),
              subtitle: s.t('bo_resaleCount', {'n': '$resale'}),
              onTap: () => context.push('/bourse'),
            ),
        ]),
      ]),
    );
  }
}
