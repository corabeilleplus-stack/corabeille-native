// Réglages › Producteurs, Communication et Directs dans l'application (propriétaire, 09/12/2026,
// troisième vague). Mêmes fonctions et mêmes règles que les rubriques du site :
// - Producteurs : producersBoard / producersSaveSettings (module, commission par catégorie,
//   relevés, invendus, contrat de dépôt-vente), directBoard / directSettingsSave (vente directe) ;
// - Communication : contactsAutoFeed / contactsAutoFeedSave, payMessagesRead / payMessageSave,
//   referralSettings / referralSettingsSave, translationSettings / translationSave ;
// - Directs : liveSettingsGet / liveSettingsSave. Les destinations et leurs clés de diffusion
//   (secrets des réseaux) restent sur le site, pour l'administration seule.
// Identité confirmée avant chaque changement ; le serveur vérifie le rôle et inscrit l'auteur.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'settings_producers_more.dart';
import '../core/identity.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'staff_settings.dart';
import '../core/json.dart';
import '../ui/sectioned_list.dart';
import '../theme.dart';

const kProducerCategories = ['ruche', 'agricole', 'transforme', 'intrants'];

/// Base commune : chargement, relecture en direct, enregistrement confirmé.
abstract class _SettingsState<T extends StatefulWidget> extends State<T>
    with WidgetsBindingObserver, LiveReload {
  Object? error;
  bool loaded = false;
  bool changed = false;
  bool saving = false;
  final Map<String, TextEditingController> ctl = {};

  @override
  bool get dirty => changed || saving;

  TextEditingController c(String k) =>
      ctl.putIfAbsent(k, TextEditingController.new);

  /// Lit le serveur et remplit le formulaire (appelé hors saisie).
  Future<void> fetch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => startLive());
  }

  @override
  void dispose() {
    stopLive();
    for (final x in ctl.values) {
      x.dispose();
    }
    super.dispose();
  }

  @override
  Future<void> reload() async {
    try {
      await fetch();
      if (mounted) {
        setState(() {
          loaded = true;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && !loaded) setState(() => error = e);
    }
  }

  void touch() => setState(() => changed = true);

  void say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  /// Enregistre : identité puis, dans l'ordre, chaque appel ; s'arrête au premier refus.
  Future<void> commit(List<(String, Map<String, dynamic>)> calls) async {
    if (calls.isEmpty) return;
    final api = AppScope.of(context).api;
    setState(() => saving = true);
    var ok = await saveWithIdentity(context, calls.first.$1, calls.first.$2);
    for (final call in calls.skip(1)) {
      if (!ok) break;
      try {
        await api.fn(call.$1, call.$2);
      } catch (e) {
        ok = false;
        if (mounted) say(errorText(context, e));
      }
    }
    if (!mounted) return;
    setState(() {
      saving = false;
      if (ok) changed = false;
    });
    if (ok) unawaited(reload());
  }

  int? intOf(String k) => int.tryParse(c(k).text.trim());
  num? numOf(String k) => num.tryParse(c(k).text.trim().replaceAll(',', '.'));

  Widget numField(
    String k,
    String label,
    bool e, {
    String? unit,
    String? hint,
  }) => TextField(
    key: Key('set-x-$k'),
    controller: c(k),
    enabled: e,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      helperText: hint,
    ),
    onChanged: (_) => touch(),
  );

  Widget textField(
    String k,
    String label,
    bool e, {
    int max = 2000,
    int lines = 1,
  }) => TextField(
    key: Key('set-x-$k'),
    controller: c(k),
    enabled: e,
    maxLength: max,
    maxLines: lines,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => touch(),
  );

  Widget saveButton(bool e, VoidCallback onSave) => e
      ? Padding(
          padding: const EdgeInsets.only(top: 16),
          child: FilledButton(
            key: const Key('set-save'),
            onPressed: changed && !saving ? onSave : null,
            child: Text(S.of(context).t('save')),
          ),
        )
      : const SizedBox.shrink();

  Widget body(BuildContext context);

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(child: ErrorState(error!, onRetry: reload));
    }
    if (!loaded) return const Center(child: CircularProgressIndicator());
    return body(context);
  }
}

String _txt(dynamic v) => v == null ? '' : '$v';

// ───────────────────────────── Producteurs ─────────────────────────────

class ProducerSettings extends StatefulWidget {
  const ProducerSettings({super.key, required this.poll});
  final bool poll;
  @override
  State<ProducerSettings> createState() => _ProducerSettingsState();
}

class _ProducerSettingsState extends _SettingsState<ProducerSettings> {
  bool _module = false;
  bool _directReady = false;
  final Set<String> _analysisCats = {};

  @override
  bool get pollEnabled => widget.poll;

  @override
  Future<void> fetch() async {
    final api = AppScope.of(context).api;
    final b = jsonMap(await api.fn('producersBoard', {}));
    Map<String, dynamic>? direct;
    try {
      direct = jsonMap(await api.fn('directBoard', {}));
    } catch (_) {}
    if (!mounted || changed) return;
    final s = jsonMap(b['settings']);
    final comm = jsonMap(s['producer_commission']);
    final d = jsonMap(direct?['settings']);
    setState(() {
      _module = s['producers_enabled'] == true;
      for (final k in kProducerCategories) {
        c('com_$k').text = _txt(comm[k]);
      }
      c('statement').text = _txt(s['producer_statement_days'] ?? 7);
      c('unsold').text = _txt(s['producer_unsold_days']);
      c('version').text = _txt(s['producer_contract_version']);
      c('contract').text = _txt(s['producer_contract_text']);
      _directReady = direct != null && direct['ready'] != false;
      for (final k in [
        'producer_proof_days',
        'producer_analysis_months',
        'producer_min_rating',
        'producer_min_reviews',
      ]) {
        c(k).text = _txt(d[k]);
      }
      _analysisCats
        ..clear()
        ..addAll([
          for (final x
              in (d['producer_analysis_categories'] as List? ?? const []))
            '$x',
        ]);
    });
  }

  Map<String, dynamic>? _payload({bool? module}) {
    final comm = <String, num>{};
    for (final k in kProducerCategories) {
      final t = c('com_$k').text.trim();
      if (t.isEmpty) continue;
      final v = numOf('com_$k');
      if (v == null || v < 0 || v > 60) return null;
      comm[k] = v;
    }
    final st = intOf('statement');
    if (st == null || st < 1 || st > 62) return null;
    final un = c('unsold').text.trim();
    final unsold = un.isEmpty ? null : intOf('unsold');
    if (un.isNotEmpty && (unsold == null || unsold < 1 || unsold > 365)) {
      return null;
    }
    return {
      'producers_enabled': module ?? _module,
      'producer_commission': comm,
      'producer_statement_days': st,
      'producer_unsold_days': unsold,
      if (c('version').text.trim().isNotEmpty)
        'producer_contract_version': c('version').text.trim(),
      if (c('contract').text.trim().isNotEmpty)
        'producer_contract_text': c('contract').text.trim(),
    };
  }

  Map<String, dynamic>? _direct() {
    num? opt(String k, num min, num max, {bool integer = true}) {
      final t = c(k).text.trim();
      if (t.isEmpty) return null;
      final v = numOf(k);
      if (v == null ||
          v < min ||
          v > max ||
          (integer && v != v.roundToDouble())) {
        throw RangeError(k);
      }
      return integer ? v.toInt() : v;
    }

    try {
      return {
        'producer_proof_days': opt('producer_proof_days', 1, 365),
        'producer_analysis_months': opt('producer_analysis_months', 1, 36),
        'producer_analysis_categories': [
          for (final k in kProducerCategories)
            if (_analysisCats.contains(k)) k,
        ],
        'producer_min_rating': opt('producer_min_rating', 1, 5, integer: false),
        'producer_min_reviews': opt('producer_min_reviews', 1, 500),
      };
    } on RangeError {
      return null;
    }
  }

  Future<void> _save() async {
    final p = _payload();
    final d = _directReady ? _direct() : const <String, dynamic>{};
    if (p == null || d == null) {
      say(S.of(context).t('set_d_rule'));
      return;
    }
    await commit([
      ('producersSaveSettings', p),
      if (_directReady) ('directSettingsSave', d),
    ]);
  }

  Future<void> _toggle(bool v) async {
    final p = _payload(module: v);
    if (p == null) {
      say(S.of(context).t('set_d_rule'));
      return;
    }
    await commit([('producersSaveSettings', p)]);
  }

  @override
  Widget body(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return SectionedList(
      children: [
        SwitchListTile(
          key: const Key('set-p-module'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_p_module')),
          subtitle: Text(s.t('set_p_moduleHint')),
          value: _module,
          onChanged: saving ? null : _toggle,
        ),
        const Divider(height: 24),
        Text(s.t('set_p_commission'), style: t.titleMedium),
        for (final k in kProducerCategories)
          numField(
            'com_$k',
            s.t('set_p_cat_$k'),
            true,
            unit: '%',
            hint: '0 – 60',
          ),
        numField(
          'statement',
          s.t('set_p_statement'),
          true,
          unit: s.t('set_days'),
          hint: '1 – 62',
        ),
        numField(
          'unsold',
          s.t('set_p_unsold'),
          true,
          unit: s.t('set_days'),
          hint: s.t('set_p_unsoldHint'),
        ),
        const Divider(height: 24),
        Text(s.t('set_p_contract'), style: t.titleMedium),
        Text(s.t('set_p_contractHint'), style: t.bodySmall),
        textField('version', s.t('set_p_version'), true, max: 40),
        textField(
          'contract',
          s.t('set_p_contractText'),
          true,
          max: 50000,
          lines: 8,
        ),
        if (_directReady) ...[
          const Divider(height: 24),
          Text(s.t('set_p_direct'), style: t.titleMedium),
          numField(
            'producer_proof_days',
            s.t('set_p_proofDays'),
            true,
            unit: s.t('set_days'),
          ),
          numField(
            'producer_analysis_months',
            s.t('set_p_analysisMonths'),
            true,
          ),
          Text(s.t('set_p_analysisCats'), style: t.titleSmall),
          Wrap(
            spacing: 6,
            children: [
              for (final k in kProducerCategories)
                FilterChip(
                  label: Text(s.t('set_p_cat_$k')),
                  selected: _analysisCats.contains(k),
                  onSelected: (v) => setState(() {
                    v ? _analysisCats.add(k) : _analysisCats.remove(k);
                    changed = true;
                  }),
                ),
            ],
          ),
          numField(
            'producer_min_rating',
            s.t('set_p_minRating'),
            true,
            hint: '1 – 5',
          ),
          numField('producer_min_reviews', s.t('set_p_minReviews'), true),
        ],
        saveButton(true, _save),
        const ReservedProductsSettings(),
        const ZoneAdminSettings(),
        const ComplianceSettingsSection(),
        const ReferralTierSettings(),
      ],
    );
  }
}

// ───────────────────────────── Communication ─────────────────────────────

const kReferralEvents = ['signup', 'first_order', 'formation_paid'];
const kReferralProfiles = [
  'membre',
  'apprenant',
  'apiculteur_en_attente',
  'apiculteur',
  'technicien',
  'livreur',
  'gestionnaire',
  'admin',
];

class CommunicationSettings extends StatefulWidget {
  const CommunicationSettings({super.key, required this.poll});
  final bool poll;
  @override
  State<CommunicationSettings> createState() => _CommunicationSettingsState();
}

class _CommunicationSettingsState
    extends _SettingsState<CommunicationSettings> {
  Map<String, dynamic>? _feed;
  List<Map<String, dynamic>> _messages = const [];
  Map<String, dynamic>? _ref;
  Map<String, dynamic>? _tr;
  bool _refOn = false;
  bool _trOn = false;
  final Map<String, String> _rewardType = {};

  @override
  bool get pollEnabled => widget.poll;

  Future<Map<String, dynamic>?> _try(String fn) async {
    try {
      return jsonMap(await AppScope.of(context).api.fn(fn, {}));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> fetch() async {
    final feed = await _try('contactsAutoFeed');
    final msgs = await _try('payMessagesRead');
    final ref = await _try('referralSettings');
    final tr = await _try('translationSettings');
    if (!mounted || changed) return;
    if (feed == null && msgs == null && ref == null && tr == null) {
      throw StateError('forbidden');
    }
    setState(() {
      _feed = feed;
      _messages = msgs?['ready'] == true ? jsonList(msgs!['items']) : const [];
      _ref = ref?['ready'] == true ? ref : null;
      _tr = tr;
      if (_ref != null) {
        _refOn = _ref!['referral_enabled'] == true;
        c('claim').text = _txt(_ref!['referral_claim_days']);
        c('voucher_days').text = _txt(_ref!['referral_voucher_days']);
        final by = jsonMap(_ref!['referral_reward_by_profile']);
        final rewards = jsonMap(_ref!['referral_rewards']);
        for (final p in kReferralProfiles) {
          _rewardType[p] = by[p] == 'voucher' ? 'voucher' : 'points';
        }
        for (final ev in kReferralEvents) {
          final r = jsonMap(rewards[ev]);
          c('pts_$ev').text = _txt(r['points']);
          c('xof_$ev').text = _txt(r['voucher_xof']);
        }
      }
      if (tr != null) {
        _trOn = tr['enabled'] == true;
        c('daily').text = _txt(tr['cap']);
      }
    });
  }

  Future<void> _feedSwitch(bool v) => commit([
    ('contactsAutoFeedSave', {'enabled': v}),
  ]);

  Future<void> _editMessage(Map<String, dynamic> m) async {
    final v = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PayMessageDialog(m: m),
    );
    if (v != null) await commit([('payMessageSave', v)]);
  }

  Future<void> _save() async {
    final s = S.of(context);
    final calls = <(String, Map<String, dynamic>)>[];
    if (_ref != null) {
      final claim = intOf('claim');
      final vdTxt = c('voucher_days').text.trim();
      final vd = vdTxt.isEmpty ? null : intOf('voucher_days');
      if (claim == null ||
          claim < 1 ||
          claim > 90 ||
          (vdTxt.isNotEmpty && (vd == null || vd < 1 || vd > 3650))) {
        say(s.t('set_d_rule'));
        return;
      }
      final rewards = <String, dynamic>{};
      for (final ev in kReferralEvents) {
        final r = <String, int>{};
        for (final (k, field, max) in [
          ('pts_$ev', 'points', 100000),
          ('xof_$ev', 'voucher_xof', 10000000),
        ]) {
          final t = c(k).text.trim();
          if (t.isEmpty) continue;
          final v = int.tryParse(t);
          if (v == null || v < 0 || v > max) {
            say(s.t('set_d_rule'));
            return;
          }
          r[field] = v;
        }
        rewards[ev] = r;
      }
      calls.add((
        'referralSettingsSave',
        {
          'referral_enabled': _refOn,
          'referral_claim_days': claim,
          'referral_voucher_days': vd,
          'referral_reward_by_profile': {
            for (final p in kReferralProfiles) p: _rewardType[p] ?? 'points',
          },
          'referral_rewards': rewards,
        },
      ));
    }
    if (_tr?['can_switch'] == true) {
      final d = intOf('daily');
      if (d == null || d < 0 || d > 50000000) {
        say(s.t('set_d_rule'));
        return;
      }
      calls.add(('translationSave', {'enabled': _trOn, 'daily_chars': d}));
    }
    await commit(calls);
  }

  @override
  Widget body(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final feedOk = _feed?['ready'] == true;
    final trEdit = _tr?['can_switch'] == true;
    return SectionedList(
      children: [
        if (_feed != null) ...[
          Text(s.t('set_c_feed'), style: t.titleMedium),
          SwitchListTile(
            key: const Key('set-c-feed'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('set_c_feedOn')),
            subtitle: Text(
              feedOk ? s.t('set_c_feedHint') : s.t('set_c_notReady'),
            ),
            value: _feed?['enabled'] == true,
            onChanged: feedOk && _feed?['can_switch'] == true && !saving
                ? _feedSwitch
                : null,
          ),
          const Divider(height: 24),
        ],
        if (_messages.isNotEmpty) ...[
          Text(s.t('set_c_pay'), style: t.titleMedium),
          Text(s.t('set_c_payHint'), style: t.bodySmall),
          for (final m in _messages)
            ListTile(
              key: Key('set-c-msg-${m['key']}'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                s.has('set_c_k_${m['key']}')
                    ? s.t('set_c_k_${m['key']}')
                    : '${m['key']}',
              ),
              subtitle: Text(
                '${m['title'] ?? ''} · ${[if (m['app'] == true) s.t('set_c_app'), if (m['sms'] == true) 'SMS', if (m['email'] == true) s.t('crm_ch_email')].join(', ')}',
              ),
              trailing: const Icon(Icons.edit),
              onTap: saving ? null : () => _editMessage(m),
            ),
          const Divider(height: 24),
        ],
        if (_ref != null) ...[
          Text(s.t('set_c_ref'), style: t.titleMedium),
          SwitchListTile(
            key: const Key('set-c-ref'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('set_c_refOn')),
            value: _refOn,
            onChanged: (v) => setState(() {
              _refOn = v;
              changed = true;
            }),
          ),
          numField(
            'claim',
            s.t('set_c_claim'),
            true,
            unit: s.t('set_days'),
            hint: '1 – 90',
          ),
          numField(
            'voucher_days',
            s.t('set_c_voucherDays'),
            true,
            unit: s.t('set_days'),
          ),
          Text(s.t('set_c_rewards'), style: t.titleSmall),
          for (final ev in kReferralEvents)
            Row(
              children: [
                Expanded(child: Text(s.t('set_c_ev_$ev'))),
                SizedBox(
                  width: 90,
                  child: numField('pts_$ev', s.t('set_c_points'), true),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 110,
                  child: numField(
                    'xof_$ev',
                    s.t('set_c_voucher'),
                    true,
                    unit: 'FCFA',
                  ),
                ),
              ],
            ),
          const SizedBox(height: 8),
          Text(s.t('set_c_byProfile'), style: t.titleSmall),
          for (final p in kReferralProfiles)
            Row(
              children: [
                Expanded(child: Text(s.t('set_c_pr_$p'))),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'points',
                      label: Text(s.t('set_c_points')),
                    ),
                    ButtonSegment(
                      value: 'voucher',
                      label: Text(s.t('set_c_voucher')),
                    ),
                  ],
                  selected: {_rewardType[p] ?? 'points'},
                  onSelectionChanged: (v) => setState(() {
                    _rewardType[p] = v.first;
                    changed = true;
                  }),
                ),
              ],
            ),
          const Divider(height: 24),
        ],
        if (_tr != null) ...[
          Text(s.t('set_c_tr'), style: t.titleMedium),
          Text(
            s.t('set_c_trUsage', {
                  'used': '${_tr!['used'] ?? 0}',
                  'cached': '${_tr!['cached'] ?? 0}',
                }) +
                (_tr!['provider_ready'] == true
                    ? ''
                    : ' · ${s.t('set_c_trNoKey')}'),
            style: t.bodySmall,
          ),
          SwitchListTile(
            key: const Key('set-c-tr'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('set_c_trOn')),
            value: _trOn,
            onChanged: trEdit
                ? (v) => setState(() {
                    _trOn = v;
                    changed = true;
                  })
                : null,
          ),
          numField(
            'daily',
            s.t('set_c_trDaily'),
            trEdit,
            hint: s.t('set_c_trDailyHint'),
          ),
        ],
        saveButton(_ref != null || trEdit, _save),
      ],
    );
  }
}

class _PayMessageDialog extends StatefulWidget {
  const _PayMessageDialog({required this.m});
  final Map<String, dynamic> m;
  @override
  State<_PayMessageDialog> createState() => _PayMessageDialogState();
}

class _PayMessageDialogState extends State<_PayMessageDialog> {
  late final _title = TextEditingController(text: '${widget.m['title'] ?? ''}');
  late final _body = TextEditingController(text: '${widget.m['body'] ?? ''}');
  late bool _app = widget.m['app'] == true;
  late bool _sms = widget.m['sms'] == true;
  late bool _email = widget.m['email'] == true;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final key = '${widget.m['key']}';
    return AlertDialog(
      title: Text(s.has('set_c_k_$key') ? s.t('set_c_k_$key') : key),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('set-c-title'),
              controller: _title,
              maxLength: 120,
              decoration: InputDecoration(labelText: s.t('set_c_title')),
            ),
            TextField(
              key: const Key('set-c-body'),
              controller: _body,
              maxLength: 600,
              maxLines: 4,
              decoration: InputDecoration(labelText: s.t('set_c_body')),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _app,
              title: Text(s.t('set_c_app')),
              onChanged: (v) => setState(() => _app = v == true),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _sms,
              title: const Text('SMS'),
              onChanged: (v) => setState(() => _sms = v == true),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _email,
              title: Text(s.t('crm_ch_email')),
              onChanged: (v) => setState(() => _email = v == true),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
          key: const Key('set-c-ok'),
          onPressed: () {
            final bad = RegExp(r'[<>]');
            if (_title.text.trim().length < 2 ||
                _body.text.trim().length < 2 ||
                bad.hasMatch(_title.text) ||
                bad.hasMatch(_body.text)) {
              setState(() => _error = s.t('set_c_msgRule'));
              return;
            }
            Navigator.pop(context, {
              'key': key,
              'title': _title.text.trim(),
              'body': _body.text.trim(),
              'app': _app,
              'sms': _sms,
              'email': _email,
            });
          },
          child: Text(s.t('save')),
        ),
      ],
    );
  }
}

// ───────────────────────────── Directs ─────────────────────────────

class LiveSettings extends StatefulWidget {
  const LiveSettings({super.key, required this.poll});
  final bool poll;
  @override
  State<LiveSettings> createState() => _LiveSettingsState();
}

class _LiveSettingsState extends _SettingsState<LiveSettings> {
  /// Relais permanent (destinationSave, destinationArchive) : dans l'application (10/12/2026).
  /// La clé collée part au serveur ; vide, l'ancienne clé est gardée. Jamais réaffichée.
  Future<void> _editDest(Map<String, dynamic>? x) async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DestSheet(dest: x),
    );
    if (v == null || !mounted) return;
    if (!await confirmIdentity(context) || !mounted) return;
    try {
      if (v['archive'] == true) {
        await AppScope.of(context).api.fn('destinationArchive', {'id': x!['id']});
      } else {
        await AppScope.of(context).api.fn('destinationSave', v);
      }
      say(s.t('set_saved'));
      await reload();
    } catch (e) {
      if (mounted) say(errorText(context, e));
    }
  }

  Map<String, dynamic> _d = const {};
  String _visibility = 'public';
  bool _replay = true;
  String _obs = 'standard';
  bool _announce = false;
  final Set<String> _channels = {};

  @override
  bool get pollEnabled => widget.poll;

  @override
  Future<void> fetch() async {
    final api = AppScope.of(context).api;
    final d = jsonMap(await api.fn('liveSettingsGet', {}));
    if (!mounted || changed) return;
    final st = jsonMap(d['settings']);
    setState(() {
      _d = d;
      _visibility = '${st['default_visibility'] ?? 'public'}';
      _replay = st['replay_default'] != false;
      _obs = '${st['obs_profile'] ?? 'standard'}';
      _announce = st['auto_announce'] == true;
      _channels
        ..clear()
        ..addAll([
          for (final x in (st['announce_channel_ids'] as List? ?? const []))
            '$x',
        ]);
      c('retention').text = _txt(st['retention_days']);
      for (final k in [
        'announce_template',
        'description_template',
        'replay_template',
      ]) {
        c(k).text = _txt(st[k]);
      }
    });
  }

  Future<void> _save() async {
    final rt = c('retention').text.trim();
    final ret = rt.isEmpty ? null : intOf('retention');
    if (rt.isNotEmpty && (ret == null || ret < 30 || ret > 3650)) {
      say(S.of(context).t('set_l_rule'));
      return;
    }
    await commit([
      (
        'liveSettingsSave',
        {
          'default_visibility': _visibility,
          'replay_default': _replay,
          'obs_profile': _obs,
          'retention_days': ret,
          'auto_announce': _announce,
          'announce_channel_ids': _channels.toList(),
          'announce_template': c('announce_template').text.trim(),
          'description_template': c('description_template').text.trim(),
          'replay_template': c('replay_template').text.trim(),
        },
      ),
    ]);
  }

  void _set(VoidCallback f) => setState(() {
    f();
    changed = true;
  });

  @override
  Widget body(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final channels = jsonList(_d['channels']);
    final dests = jsonList(_d['destinations']);
    final canAnnounce = _d['can_announce'] == true;
    return SectionedList(
      children: [
        if (_d['configured'] != true)
          Text(s.t('set_l_notConfigured'), style: t.bodySmall),
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: const Key('set-l-visibility'),
          initialValue: _visibility,
          decoration: InputDecoration(labelText: s.t('set_l_visibility')),
          items: [
            for (final v in const ['public', 'members', 'registrants'])
              DropdownMenuItem(value: v, child: Text(s.t('set_l_v_$v'))),
          ],
          onChanged: (v) => _set(() => _visibility = v ?? 'public'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_l_replay')),
          value: _replay,
          onChanged: (v) => _set(() => _replay = v),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _obs,
          decoration: InputDecoration(labelText: s.t('set_l_obs')),
          items: [
            for (final v in const ['economy', 'mobile', 'standard', 'hd'])
              DropdownMenuItem(value: v, child: Text(s.t('set_l_o_$v'))),
          ],
          onChanged: (v) => _set(() => _obs = v ?? 'standard'),
        ),
        numField(
          'retention',
          s.t('set_l_retention'),
          true,
          unit: s.t('set_days'),
          hint: s.t('set_l_retentionHint'),
        ),
        const Divider(height: 24),
        Text(s.t('set_l_announce'), style: t.titleMedium),
        SwitchListTile(
          key: const Key('set-l-announce'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_l_autoAnnounce')),
          subtitle: canAnnounce ? null : Text(s.t('set_l_noPublish')),
          value: _announce,
          onChanged: canAnnounce || _announce
              ? (v) => _set(() => _announce = v)
              : null,
        ),
        for (final ch in channels)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _channels.contains('${ch['id']}'),
            title: Text('${ch['account_name'] ?? ch['network']}'),
            subtitle: Text('${ch['network'] ?? ''}'),
            onChanged: (v) => _set(
              () => v == true
                  ? _channels.add('${ch['id']}')
                  : _channels.remove('${ch['id']}'),
            ),
          ),
        textField(
          'announce_template',
          s.t('set_l_tplAnnounce'),
          true,
          lines: 3,
        ),
        textField(
          'description_template',
          s.t('set_l_tplDesc'),
          true,
          max: 1000,
          lines: 3,
        ),
        textField('replay_template', s.t('set_l_tplReplay'), true, lines: 3),
        saveButton(true, _save),
        const Divider(height: 32),
        Text(s.t('set_l_dests'), style: t.titleMedium),
        Text(s.t('set_l_destsHint'), style: t.bodySmall),
        for (final x in dests)
          ListTile(
            key: Key('set-l-dest-${x['id']}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              x['key_status'] == 'ok' || x['key_status'] == 'auto'
                  ? Icons.check_circle
                  : Icons.warning_amber,
              color: x['key_status'] == 'ok' || x['key_status'] == 'auto'
                  ? Status.success(context)
                  : Status.danger(context),
            ),
            title: Text('${x['label'] ?? x['network']}'),
            subtitle: Text(
              '${x['network'] ?? ''} · ${s.has('set_l_k_${x['key_status']}') ? s.t('set_l_k_${x['key_status']}') : x['key_status']}'
              '${x['auto_attach'] == true ? ' · ${s.t('set_l_auto')}' : ''}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editDest(x),
          ),
        TextButton.icon(
          key: const Key('set-l-dest-new'),
          onPressed: () => _editDest(null),
          icon: const Icon(Icons.add),
          label: Text(s.t('set_l_destAdd')),
        ),
      ],
    );
  }
}

class _DestSheet extends StatefulWidget {
  const _DestSheet({this.dest});
  final Map<String, dynamic>? dest;
  @override
  State<_DestSheet> createState() => _DestSheetState();
}

const _kDestNetworks = ['youtube', 'facebook', 'instagram', 'tiktok', 'x', 'linkedin', 'twitch', 'kick', 'dailymotion', 'rumble', 'other'];

class _DestSheetState extends State<_DestSheet> {
  late final Map<String, dynamic> _d = widget.dest ?? const {};
  late final _label = TextEditingController(text: '${_d['label'] ?? ''}');
  late final _url = TextEditingController(text: '${_d['server_url'] ?? ''}');
  final _key = TextEditingController();
  late final _notes = TextEditingController(text: '${_d['notes'] ?? ''}');
  late String _network = _kDestNetworks.contains(_d['network']) ? '${_d['network']}' : 'youtube';
  late String _keyMode = _d['key_mode'] == 'per_session' ? 'per_session' : 'permanent';
  late bool _auto = _d['auto_attach'] == true;
  late final bool _facebook = _d['mode'] == 'facebook_page';

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    _key.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final urlOk = _facebook || RegExp(r'^rtmps?://\S+$').hasMatch(_url.text.trim());
    final keyOk = _key.text.trim().isEmpty || _key.text.trim().length >= 4;
    final ok = _label.text.trim().isNotEmpty && urlOk && keyOk;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.dest == null ? s.t('set_l_destAdd') : s.t('set_l_destEdit'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (!_facebook)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _network,
                decoration: InputDecoration(labelText: s.t('std_network')),
                items: [for (final n in _kDestNetworks) DropdownMenuItem(value: n, child: Text(n == 'other' ? s.t('std_otherNet') : n))],
                onChanged: (v) => setState(() => _network = v ?? _network),
              ),
            TextField(
              key: const Key('dest-label'),
              controller: _label,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('std_outLabel')),
            ),
            if (!_facebook) ...[
              TextField(
                key: const Key('dest-url'),
                controller: _url,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: s.t('std_outUrl'), hintText: 'rtmps://…'),
              ),
              TextField(
                key: const Key('dest-key'),
                controller: _key,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.t('std_outKey'),
                  helperText: _d['has_key'] == true ? s.t('set_l_keyKeep') : s.t('std_outKeyHelp'),
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'permanent', label: Text(s.t('set_l_keyPermanent'))),
                  ButtonSegment(value: 'per_session', label: Text(s.t('set_l_keyPerSession'))),
                ],
                selected: {_keyMode},
                onSelectionChanged: (v) => setState(() => _keyMode = v.first),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _auto,
              title: Text(s.t('set_l_auto')),
              subtitle: Text(s.t('set_l_autoHelp')),
              onChanged: (v) => setState(() => _auto = v),
            ),
            TextField(controller: _notes, maxLength: 1000, maxLines: 2, decoration: InputDecoration(labelText: s.t('frm_note'))),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('dest-save'),
              onPressed: ok
                  ? () => Navigator.pop(context, {
                      'id': ?_d['id'],
                      'network': _facebook ? (_d['network'] ?? 'facebook') : _network,
                      'label': _label.text.trim(),
                      'mode': _facebook ? 'facebook_page' : 'manual',
                      if (_facebook) 'channel_id': _d['channel_id'],
                      if (!_facebook) 'server_url': _url.text.trim(),
                      if (_key.text.trim().isNotEmpty) 'key': _key.text.trim(),
                      'key_mode': _keyMode,
                      'auto_attach': _auto,
                      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
                    })
                  : null,
              child: Text(s.t('save')),
            ),
            if (widget.dest != null)
              TextButton.icon(
                key: const Key('dest-archive'),
                onPressed: () => Navigator.pop(context, {'archive': true}),
                icon: const Icon(Icons.archive_outlined),
                label: Text(s.t('set_l_destArchive')),
              ),
          ],
        ),
      ),
    );
  }
}
