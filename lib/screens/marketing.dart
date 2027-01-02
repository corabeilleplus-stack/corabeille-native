// Marketing avec consentement (0194 → 0197) dans l'application : mêmes fonctions et mêmes règles
// que le site.
//  • Toute personne connectée : « Recevoir nos nouvelles » (mktSignupApp : double confirmation par
//    le lien reçu, même réponse quelle que soit l'adresse) et « Espace professionnels »
//    (mktProRequestApp). La session remplace l'anti-robot du site ; limite d'essais par compte.
//  • Équipe (administration, responsables marketing et commercial, boutique ; comptable en
//    lecture) : suggestions de la semaine (mktSuggestions, décision de l'administrateur),
//    enseignements (mktInsights), campagnes (préparer ; l'administrateur seul valide et envoie),
//    abonnés et demandes des professionnels (mktBoard, mktProStatus).
// Préférences et désinscription : par le lien reçu dans chaque message (page du site).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

const kMarketingRoles = {'admin', 'marketing_manager', 'commercial_manager', 'shop_manager', 'accountant'};
const kInterests = ['miel', 'produits_ruche', 'formations', 'materiel', 'services', 'actualites'];
const kSegments = ['hotel', 'restaurant', 'boutique', 'entreprise', 'cooperative', 'institution', 'autre'];

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Numéro béninois saisi librement → format international (+229…), sinon tel quel.
String normalizePhone(String v) {
  final d = v.replaceAll(RegExp(r'[\s.-]'), '');
  if (RegExp(r'^\+[0-9]{8,15}$').hasMatch(d)) return d;
  if (RegExp(r'^00[0-9]{8,15}$').hasMatch(d)) return '+${d.substring(2)}';
  if (RegExp(r'^01[0-9]{8}$').hasMatch(d)) return '+229$d';
  return d;
}

String mktError(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('mk_err_${e.message}')) return s.t('mk_err_${e.message}');
  return errorText(context, e);
}

Widget _chips(BuildContext context, List<String> all, Set<String> selected, String prefix, void Function(String) toggle) => Wrap(
  spacing: 8,
  runSpacing: 4,
  children: [
    for (final i in all)
      FilterChip(
        key: Key('$prefix-$i'),
        label: Text(S.of(context).t('mk_int_$i')),
        selected: selected.contains(i),
        onSelected: (_) => toggle(i),
      ),
  ],
);

// ─────────────────────────── Recevoir nos nouvelles ───────────────────────────

class NewsletterScreen extends StatefulWidget {
  const NewsletterScreen({super.key});
  @override
  State<NewsletterScreen> createState() => _NewsletterScreenState();
}

class _NewsletterScreenState extends State<NewsletterScreen> {
  String _channel = 'email';
  final _name = TextEditingController();
  final _address = TextEditingController();
  final Set<String> _interests = {};
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  String get _value => _channel == 'email' ? _address.text.trim().toLowerCase() : normalizePhone(_address.text);
  bool get _valid =>
      _name.text.trim().length >= 2 &&
      (_channel == 'email' ? _email.hasMatch(_value) : RegExp(r'^\+[0-9]{8,15}$').hasMatch(_value));

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('mktSignupApp', {
        'channel': _channel,
        'address': _value,
        'name': _name.text.trim(),
        'interests': [for (final i in kInterests) if (_interests.contains(i)) i],
        'source': 'application',
      });
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(mktError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mk_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.t('mk_intro')),
          const SizedBox(height: 16),
          if (_sent)
            Card(
              key: const Key('mk-sent'),
              color: toneColor(context, Tone.ok),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.t(_channel == 'email' ? 'mk_sentEmail' : 'mk_sentWhatsapp')),
              ),
            )
          else ...[
            SegmentedButton<String>(
              key: const Key('mk-channel'),
              segments: [
                ButtonSegment(value: 'email', label: Text(s.t('mk_email'))),
                ButtonSegment(value: 'whatsapp', label: Text(s.t('mk_whatsapp'))),
              ],
              selected: {_channel},
              onSelectionChanged: (v) => setState(() {
                _channel = v.first;
                _address.clear();
              }),
            ),
            TextField(
              key: const Key('mk-name'),
              controller: _name,
              maxLength: 120,
              decoration: InputDecoration(labelText: s.t('mk_name')),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              key: const Key('mk-address'),
              controller: _address,
              keyboardType: _channel == 'email' ? TextInputType.emailAddress : TextInputType.phone,
              decoration: InputDecoration(
                labelText: s.t(_channel == 'email' ? 'mk_emailAddress' : 'mk_whatsappNumber'),
                hintText: _channel == 'email' ? null : '+229 01 …',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text(s.t('mk_interests')),
            _chips(context, kInterests, _interests, 'mk-int', (i) => setState(() => _interests.contains(i) ? _interests.remove(i) : _interests.add(i))),
            const SizedBox(height: 12),
            Text(s.t('mk_legal'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('mk-subscribe'),
              onPressed: _busy || !_valid ? null : _submit,
              child: Text(s.t('mk_subscribe')),
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton.icon(
            key: const Key('mk-open-pro'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProRequestScreen())),
            icon: const Icon(Icons.storefront_outlined),
            label: Text(s.t('mk_proLink')),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Espace professionnels ───────────────────────────

class ProRequestScreen extends StatefulWidget {
  const ProRequestScreen({super.key});
  @override
  State<ProRequestScreen> createState() => _ProRequestScreenState();
}

class _ProRequestScreenState extends State<ProRequestScreen> {
  final _c = {for (final k in ['company', 'name', 'email', 'phone', 'city', 'need', 'volume']) k: TextEditingController()};
  String _segment = 'hotel';
  bool _consent = false;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _t(String k) => _c[k]!.text.trim();
  String get _phone => _t('phone').isEmpty ? '' : normalizePhone(_t('phone'));
  bool get _valid {
    final email = _t('email').toLowerCase();
    return _t('company').length >= 2 &&
        _t('name').length >= 2 &&
        _t('need').length >= 10 &&
        (email.isNotEmpty || _phone.isNotEmpty) &&
        (email.isEmpty || _email.hasMatch(email)) &&
        (_phone.isEmpty || RegExp(r'^\+[0-9]{8,15}$').hasMatch(_phone));
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('mktProRequestApp', {
        'company': _t('company'),
        'name': _t('name'),
        'email': _t('email').toLowerCase(),
        'phone': _phone,
        if (_t('city').isNotEmpty) 'city': _t('city'),
        'segment': _segment,
        'need': _t('need'),
        if (_t('volume').isNotEmpty) 'volume': _t('volume'),
        'consent': _consent,
        'source': 'application',
      });
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(mktError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _f(String k, String label, {TextInputType? type, int maxLines = 1, int? max}) => TextField(
    key: Key('pro-$k'),
    controller: _c[k],
    keyboardType: type,
    maxLines: maxLines,
    maxLength: max,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mk_proTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.t('mk_proIntro')),
          const SizedBox(height: 12),
          if (_sent)
            Card(
              key: const Key('pro-sent'),
              color: toneColor(context, Tone.ok),
              child: Padding(padding: const EdgeInsets.all(12), child: Text(s.t('mk_proSent'))),
            )
          else ...[
            _f('company', s.t('mk_proCompany'), max: 120),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const Key('pro-segment'),
              initialValue: _segment,
              decoration: InputDecoration(labelText: s.t('mk_proSegment')),
              items: [for (final g in kSegments) DropdownMenuItem(value: g, child: Text(s.t('mk_seg_$g')))],
              onChanged: (v) => setState(() => _segment = v ?? _segment),
            ),
            _f('name', s.t('mk_name'), max: 120),
            _f('city', s.t('mk_proCity'), max: 80),
            _f('email', s.t('mk_emailAddress'), type: TextInputType.emailAddress),
            _f('phone', s.t('mk_proPhone'), type: TextInputType.phone),
            Text(s.t('mk_proReachable'), style: Theme.of(context).textTheme.bodySmall),
            _f('need', s.t('mk_proNeed'), maxLines: 4, max: 2000),
            _f('volume', s.t('mk_proVolume'), max: 120),
            CheckboxListTile(
              key: const Key('pro-consent'),
              contentPadding: EdgeInsets.zero,
              value: _consent,
              onChanged: (v) => setState(() => _consent = v ?? false),
              title: Text(s.t('mk_proConsent')),
            ),
            Text(s.t('mk_proLegal'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('pro-send'),
              onPressed: _busy || !_valid ? null : _submit,
              child: Text(s.t('mk_proSend')),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────── Équipe ───────────────────────────

class StaffMarketingScreen extends StatelessWidget {
  const StaffMarketingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('mk_staffTitle')),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: s.t('mk_tabSuggestions')),
              Tab(text: s.t('mk_tabInsights')),
              Tab(text: s.t('mk_tabCampaigns')),
              Tab(text: s.t('mk_tabAudience')),
            ],
          ),
        ),
        body: const TabBarView(children: [_SuggestionsTab(), _InsightsTab(), _CampaignsTab(), _AudienceTab()]),
      ),
    );
  }
}

/// Chargement commun d'un onglet : données, erreur, rechargement.
mixin _Loads<T extends StatefulWidget> on State<T> {
  Map<String, dynamic>? data;
  Object? error;
  bool _started = false;
  String get fnName;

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
      final d = jsonMap(await AppScope.of(context).api.fn(fnName));
      if (mounted) setState(() => (data = d, error = null));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<bool> run(String fn, Map<String, dynamic> body, String done) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).api.fn(fn, body);
      messenger.showSnackBar(SnackBar(content: Text(s.t(done))));
      await load();
      return true;
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(mktError(context, e))));
      return false;
    }
  }

  Widget frame(Widget Function(Map<String, dynamic> d) body) {
    if (error != null) return Center(child: ErrorState(error!, onRetry: load));
    if (data == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(onRefresh: load, child: body(data!));
  }
}

class _SuggestionsTab extends StatefulWidget {
  const _SuggestionsTab();
  @override
  State<_SuggestionsTab> createState() => _SuggestionsTabState();
}

class _SuggestionsTabState extends State<_SuggestionsTab> with _Loads {
  @override
  String get fnName => 'mktSuggestions';
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return frame((d) {
      final weeks = jsonList(d['weeks']);
      final cur = weeks.isEmpty ? null : weeks.first;
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (d['ai_ready'] != true)
            Card(
              key: const Key('mk-ai-off'),
              color: toneColor(context, Tone.warn),
              child: Padding(padding: const EdgeInsets.all(12), child: Text(s.t(d['can_decide'] == true ? 'mk_aiOffAdmin' : 'mk_aiOff'))),
            ),
          if (d['can_decide'] == true && d['ai_ready'] == true)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('mk-generate'),
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        await run('mktSuggestionsGenerate', {}, 'mk_generated');
                        if (mounted) setState(() => _busy = false);
                      },
                child: Text(s.t('mk_generate')),
              ),
            ),
          Text(s.t('mk_sugHelp'), style: t.bodySmall),
          const SizedBox(height: 8),
          if (cur == null) EmptyState(s.t('mk_sugNone'), icon: Icons.auto_awesome_outlined),
          if (cur != null) ...[
            Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('${cur['summary'] ?? ''}'))),
            for (final (i, it) in jsonList(cur['items']).indexed)
              Card(
                key: Key('mk-sug-$i'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${s.t('mk_priority', {'n': '${it['priority']}'})} · ${it['title']}', style: t.titleSmall),
                      const SizedBox(height: 4),
                      Text('${s.t('mk_why')} ${it['why']}'),
                      Text('${s.t('mk_action')} ${it['action']}'),
                      const SizedBox(height: 6),
                      Builder(builder: (context) {
                        final dec = jsonMap(jsonMap(cur['decisions'])['$i']);
                        if (dec.isNotEmpty) return Text(s.t('mk_decided_${dec['decision']}'), style: t.bodySmall);
                        if (d['can_decide'] != true) return const SizedBox.shrink();
                        return Wrap(spacing: 8, children: [
                          FilledButton(
                            key: Key('mk-accept-$i'),
                            onPressed: () => run('mktSuggestionDecide', {'id': cur['id'], 'index': i, 'decision': 'accepted'}, 'mk_decisionSaved'),
                            child: Text(s.t('mk_accept')),
                          ),
                          OutlinedButton(
                            key: Key('mk-dismiss-$i'),
                            onPressed: () => run('mktSuggestionDecide', {'id': cur['id'], 'index': i, 'decision': 'dismissed'}, 'mk_decisionSaved'),
                            child: Text(s.t('mk_dismiss')),
                          ),
                        ]);
                      }),
                      if (it['kind'] == 'campaign' && d['can_prepare'] == true)
                        TextButton(
                          key: Key('mk-draft-$i'),
                          onPressed: () => run('mktCampaignSave', {
                            'title': '${it['title']}'.substring(0, '${it['title']}'.length.clamp(0, 120)),
                            'subject': '${it['title']}'.substring(0, '${it['title']}'.length.clamp(0, 150)),
                            'body': '${it['action']}'.length >= 10 ? '${it['action']}' : '${it['action']} — ${it['why']}',
                            'link': '',
                            'channels': ['email'],
                            'interests': <String>[],
                            'important': false,
                          }, 'mk_drafted'),
                          child: Text(s.t('mk_toDraft')),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      );
    });
  }
}

class _InsightsTab extends StatefulWidget {
  const _InsightsTab();
  @override
  State<_InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends State<_InsightsTab> with _Loads {
  @override
  String get fnName => 'mktInsights';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return frame((d) {
      final r = jsonMap(d['readiness']);
      final next = jsonMap(r['next']);
      final segs = d['segments'] == null ? null : jsonMap(d['segments']);
      final forecasts = jsonList(d['forecasts']);
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (d['can_recompute'] == true)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('mk-recompute'),
                onPressed: () => run('mktRecompute', {}, 'mk_recomputed'),
                child: Text(s.t('mk_recompute')),
              ),
            ),
          Card(
            key: const Key('mk-readiness'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.t('mk_level'), style: t.titleSmall),
                Text(s.t('mk_lvl_${r['level'] ?? 'starting'}'), style: t.titleMedium),
                if (next.isNotEmpty)
                  Text(s.t('mk_next', {
                    'level': s.t('mk_lvl_${next['level']}'),
                    'orders': '${r['orders'] ?? 0}/${next['orders']}',
                    'months': '${r['months'] ?? 0}/${next['months']}',
                    'customers': asInt(next['customers']) == 0 ? '—' : '${r['customers'] ?? 0}/${next['customers']}',
                  })),
              ]),
            ),
          ),
          if (segs != null) ...[
            const SizedBox(height: 8),
            Text(s.t('mk_segments'), style: t.titleSmall),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final g in ['new', 'promising', 'loyal', 'one_time', 'at_risk', 'lost'])
                Chip(key: Key('mk-seg-$g'), label: Text('${s.t('mk_seg_c_$g')} : ${segs[g] ?? 0}')),
            ]),
          ],
          const SizedBox(height: 8),
          Text(s.t('mk_forecasts'), style: t.titleSmall),
          if (forecasts.isEmpty) Text(s.t('mk_noForecast'), style: t.bodySmall),
          for (final f in forecasts)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${f['category']} · ${'${f['month']}'.substring(0, 7)}'),
              trailing: Text(f['method'] == 'actual'
                  ? fcfa(context, asInt(f['actual_xof']))
                  : '${fcfa(context, asInt(f['forecast_xof']))} (${s.t('mk_method_${f['method']}')})'),
            ),
        ],
      );
    });
  }
}

class _CampaignsTab extends StatefulWidget {
  const _CampaignsTab();
  @override
  State<_CampaignsTab> createState() => _CampaignsTabState();
}

class _CampaignsTabState extends State<_CampaignsTab> with _Loads {
  @override
  String get fnName => 'mktCampaigns';

  Future<void> _new() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const CampaignFormScreen()));
    if (ok == true) await load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return frame((d) {
      final list = jsonList(d['campaigns']);
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(s.t(d['can_send'] == true ? 'mk_campHintAdmin' : d['can_prepare'] == true ? 'mk_campHintPrepare' : 'mk_campHintView'), style: t.bodySmall),
          if (d['can_prepare'] == true)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(key: const Key('mk-camp-new'), onPressed: _new, icon: const Icon(Icons.add), label: Text(s.t('mk_campNew'))),
            ),
          if (list.isEmpty) EmptyState(s.t('mk_campNone'), icon: Icons.campaign_outlined),
          for (final c in list)
            Card(
              key: Key('mk-camp-${c['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${c['title']}', style: t.titleSmall),
                  Text('${s.t('mk_cst_${c['status']}')} · ${s.t('mk_campStats', {
                    'queued': '${jsonMap(c['stats'])['queued'] ?? 0}',
                    'skipped': '${jsonMap(c['stats'])['skipped'] ?? 0}',
                    'clicked': '${jsonMap(c['stats'])['clicked'] ?? 0}',
                  })}', style: t.bodySmall),
                  Text('${c['subject']}'),
                  if (c['status'] == 'draft' || {'scheduled', 'sending'}.contains(c['status']))
                    Wrap(spacing: 8, children: [
                      if (c['status'] == 'draft')
                        TextButton(
                          key: Key('mk-camp-preview-${c['id']}'),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final p = jsonMap(await AppScope.of(context).api.fn('mktCampaignPreview', {'id': c['id']}));
                              messenger.showSnackBar(SnackBar(
                                content: Text(s.t('mk_campPreview', {'total': '${p['total']}', 'email': '${p['email']}', 'whatsapp': '${p['whatsapp']}'})),
                              ));
                            } catch (e) {
                              if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(mktError(context, e))));
                            }
                          },
                          child: Text(s.t('mk_campCount')),
                        ),
                      if (c['status'] == 'draft' && d['can_send'] == true)
                        FilledButton(
                          key: Key('mk-camp-send-${c['id']}'),
                          onPressed: () => run('mktCampaignStart', {'id': c['id']}, 'mk_campStarted'),
                          child: Text(s.t('mk_campSend')),
                        ),
                      if (d['can_send'] == true)
                        TextButton(
                          key: Key('mk-camp-cancel-${c['id']}'),
                          style: TextButton.styleFrom(foregroundColor: Status.danger(context)),
                          onPressed: () => run('mktCampaignCancel', {'id': c['id']}, 'mk_campCancelled'),
                          child: Text(s.t('mk_campCancel')),
                        ),
                    ]),
                ]),
              ),
            ),
        ],
      );
    });
  }
}

/// Brouillon de campagne : préparé par la boutique ou les responsables ; validé par l'admin.
class CampaignFormScreen extends StatefulWidget {
  const CampaignFormScreen({super.key});
  @override
  State<CampaignFormScreen> createState() => _CampaignFormScreenState();
}

class _CampaignFormScreenState extends State<CampaignFormScreen> {
  final _title = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  final _link = TextEditingController();
  final Set<String> _channels = {'email'};
  final Set<String> _interests = {};
  bool _important = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_title, _subject, _body, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  static final _siteLink = RegExp(r'^(/([^/]\S*)?|https://(www\.)?corabeille\.com(/\S*)?)$');
  bool get _linkOk => _link.text.trim().isEmpty || _siteLink.hasMatch(_link.text.trim());
  bool get _valid =>
      _title.text.trim().length >= 3 && _subject.text.trim().length >= 3 && _body.text.trim().length >= 10 && _channels.isNotEmpty && _linkOk;

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('mktCampaignSave', {
        'title': _title.text.trim(),
        'subject': _subject.text.trim(),
        'body': _body.text.trim(),
        'link': _link.text.trim(),
        'channels': [for (final c in ['email', 'whatsapp']) if (_channels.contains(c)) c],
        'interests': [for (final i in kInterests) if (_interests.contains(i)) i],
        'important': _important,
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('mk_campSaved'))));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(mktError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    TextField f(TextEditingController c, String label, String key, {int maxLines = 1, int? max, String? error}) => TextField(
      key: Key(key),
      controller: c,
      maxLines: maxLines,
      maxLength: max,
      decoration: InputDecoration(labelText: label, errorText: error),
      onChanged: (_) => setState(() {}),
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mk_campNew'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          f(_title, s.t('mk_campTitle'), 'camp-title', max: 120),
          f(_subject, s.t('mk_campSubject'), 'camp-subject', max: 150),
          f(_body, s.t('mk_campBody'), 'camp-body', maxLines: 6, max: 4000),
          f(_link, s.t('mk_campLink'), 'camp-link', max: 500, error: _linkOk ? null : s.t('mk_campLinkHint')),
          Text(s.t('mk_campChannels')),
          Wrap(spacing: 8, children: [
            for (final c in ['email', 'whatsapp'])
              FilterChip(
                key: Key('camp-ch-$c'),
                label: Text(s.t(c == 'email' ? 'mk_email' : 'mk_whatsapp')),
                selected: _channels.contains(c),
                onSelected: (_) => setState(() => _channels.contains(c) ? _channels.remove(c) : _channels.add(c)),
              ),
          ]),
          const SizedBox(height: 8),
          Text(s.t('mk_campInterests')),
          _chips(context, kInterests, _interests, 'camp-int', (i) => setState(() => _interests.contains(i) ? _interests.remove(i) : _interests.add(i))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _important,
            onChanged: (v) => setState(() => _important = v),
            title: Text(s.t('mk_campImportant')),
          ),
          FilledButton(key: const Key('camp-save'), onPressed: _busy || !_valid ? null : _save, child: Text(s.t('mk_campSaveDraft'))),
        ],
      ),
    );
  }
}

class _AudienceTab extends StatefulWidget {
  const _AudienceTab();
  @override
  State<_AudienceTab> createState() => _AudienceTabState();
}

class _AudienceTabState extends State<_AudienceTab> with _Loads {
  @override
  String get fnName => 'mktBoard';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return frame((d) {
      final st = jsonMap(d['stats']);
      final reqs = d['requests'] == null ? null : jsonList(d['requests']);
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, v) in [
              ('mk_subscribed', st['subscribed']),
              ('mk_email', st['email']),
              ('mk_whatsapp', st['whatsapp']),
              ('mk_unsubscribed', st['unsubscribed']),
            ])
              Chip(label: Text('${s.t(k)} : ${v ?? 0}')),
          ]),
          if (reqs != null) ...[
            const SizedBox(height: 12),
            Text(s.t('mk_requests'), style: t.titleSmall),
            if (reqs.isEmpty) Text(s.t('mk_noRequests'), style: t.bodySmall),
            for (final r in reqs)
              Card(
                key: Key('mk-req-${r['id']}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['company']}', style: t.titleSmall),
                    Text([s.t('mk_seg_${r['segment']}'), if (r['city'] != null) '${r['city']}'].join(' · '), style: t.bodySmall),
                    Text('${r['need']}'),
                    Text([r['full_name'], r['email'], r['phone']].where((x) => x != null && '$x'.isNotEmpty).join(' · '), style: t.bodySmall),
                    if (d['can_status'] == true)
                      DropdownButton<String>(
                        key: Key('mk-req-status-${r['id']}'),
                        value: '${r['status']}',
                        items: [for (final x in ['new', 'contacted', 'won', 'lost']) DropdownMenuItem(value: x, child: Text(s.t('mk_rst_$x')))],
                        onChanged: (v) => v == null ? null : run('mktProStatus', {'id': r['id'], 'status': v}, 'mk_statusSaved'),
                      )
                    else
                      Text(s.t('mk_rst_${r['status']}'), style: t.bodySmall),
                  ]),
                ),
              ),
          ],
        ],
      );
    });
  }
}
