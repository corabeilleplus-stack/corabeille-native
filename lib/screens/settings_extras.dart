// Sous-rubriques de Ventes et d'Entreprise dans l'application (propriétaire, 09/12/2026).
// Mêmes fonctions que les panneaux du site (src/components/admin/settings/*) :
// acomptes (depositSettings / depositSettingsSave), annulation par le client
// (memberCancelSettings / Save), alertes favoris (favoriteAlertsSettings / Save), abonnements
// (subscriptionSettingsGet / Save), fidélité (loyaltySettingsGet / Save), suppression de compte
// (accountDeletionAdmin, accountDeletionSettingsSave, accountDeletionCancel), taux de TVA
// (taxSettings / taxSettingsSave), AIB (aibSettings / aibSettingsSave).
// Restent sur le site, administration seule : copie des photos de profil (opération technique
// ponctuelle) et clients d'étiquetage (clés d'accès secrètes).
// Identité confirmée avant chaque changement ; le serveur vérifie le rôle et journalise.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../ui/common.dart';
import 'staff_settings.dart';
import '../core/json.dart';
import '../ui/sectioned_list.dart';

/// Page d'une sous-rubrique.
class SubSettingsPage extends StatelessWidget {
  const SubSettingsPage({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: child,
  );
}

/// Liens vers les sous-rubriques (sous Ventes ou Entreprise).
class SettingsExtrasLinks extends StatelessWidget {
  const SettingsExtrasLinks({
    super.key,
    required this.section,
    required this.admin,
    this.poll = true,
  });
  final String section;
  final bool admin;
  final bool poll;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = section == 'ventes'
        ? <(String, IconData, Widget Function())>[
            ('acomptes', Icons.savings_outlined, () => _Deposits(poll: poll)),
            (
              'annulation',
              Icons.cancel_outlined,
              () => _SimpleSwitch(
                poll: poll,
                get: 'memberCancelSettings',
                save: 'memberCancelSettingsSave',
                label: 'set_x_cancelOn',
                hint: 'set_x_cancelHint',
              ),
            ),
            (
              'favoris',
              Icons.favorite_border,
              () => _SimpleSwitch(
                poll: poll,
                get: 'favoriteAlertsSettings',
                save: 'favoriteAlertsSettingsSave',
                label: 'set_x_favOn',
                hint: 'set_x_favHint',
              ),
            ),
            ('abonnements', Icons.autorenew, () => _Subscriptions(poll: poll)),
            ('fidelite', Icons.loyalty_outlined, () => _Loyalty(poll: poll)),
            if (admin)
              (
                'suppression',
                Icons.person_remove_outlined,
                () => _Deletion(poll: poll),
              ),
          ]
        : <(String, IconData, Widget Function())>[
            if (admin) ('tva', Icons.percent, () => _Vat(poll: poll)),
            if (admin)
              ('aib', Icons.account_balance_outlined, () => _Aib(poll: poll)),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (key, icon, page) in items)
          ListTile(
            key: Key('set-sub-$key'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon),
            title: Text(s.t('set_sub_$key')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SubSettingsPage(title: s.t('set_sub_$key'), child: page()),
              ),
            ),
          ),
      ],
    );
  }
}

/// Base : lecture, relecture en direct, enregistrement confirmé.
abstract class _Base<T extends StatefulWidget> extends State<T>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? data;
  Object? error;
  bool changed = false;
  bool saving = false;
  final Map<String, TextEditingController> ctl = {};
  String get getFn;
  bool get poll;

  @override
  bool get dirty => changed || saving;
  @override
  bool get pollEnabled => poll;

  TextEditingController c(String k) =>
      ctl.putIfAbsent(k, TextEditingController.new);

  /// Remplit le formulaire à partir des données du serveur.
  void fill(Map<String, dynamic> d);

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
      final d = jsonMap(await AppScope.of(context).api.fn(getFn, {}));
      if (!mounted || changed) return;
      setState(() {
        data = d;
        fill(d);
        error = null;
      });
    } catch (e) {
      if (mounted && data == null) setState(() => error = e);
    }
  }

  void touch() => setState(() => changed = true);
  void say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  int? intOf(String k) => int.tryParse(c(k).text.trim());
  num? numOf(String k) => num.tryParse(c(k).text.trim().replaceAll(',', '.'));

  Future<bool> save(String fn, Map<String, dynamic> body) async {
    setState(() => saving = true);
    final ok = await saveWithIdentity(context, fn, body);
    if (!mounted) return ok;
    setState(() {
      saving = false;
      if (ok) changed = false;
    });
    if (ok) unawaited(reload());
    return ok;
  }

  Widget numField(
    String k,
    String label,
    bool e, {
    String? unit,
    String? hint,
  }) => TextField(
    key: Key('set-y-$k'),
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

  Widget content(BuildContext context, Map<String, dynamic> d);

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(child: ErrorState(error!, onRetry: reload));
    }
    final d = data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['ready'] == false) {
      return Center(child: Text(S.of(context).t('set_c_notReady')));
    }
    return SectionedList(
      children: [
        if (d['can_edit'] == false) readOnlyNote(context),
        content(context, d),
      ],
    );
  }
}

String _t(dynamic v) => v == null ? '' : '$v';

// ── Acomptes ──
class _Deposits extends StatefulWidget {
  const _Deposits({required this.poll});
  final bool poll;
  @override
  State<_Deposits> createState() => _DepositsState();
}

class _DepositsState extends _Base<_Deposits> {
  bool _on = false;
  @override
  String get getFn => 'depositSettings';
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {
    _on = d['deposits_enabled'] == true;
    c('due').text = _t(d['balance_due_days']);
  }

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final e = d['can_edit'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('set-y-deposits'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_x_depositsOn')),
          subtitle: Text(s.t('set_x_depositsHint')),
          value: _on,
          onChanged: e
              ? (v) => setState(() {
                  _on = v;
                  changed = true;
                })
              : null,
        ),
        numField(
          'due',
          s.t('set_x_balanceDue'),
          e,
          unit: s.t('set_days'),
          hint: s.t('set_x_balanceDueHint'),
        ),
        saveButton(e, () {
          final t = c('due').text.trim();
          final v = t.isEmpty ? null : intOf('due');
          if (t.isNotEmpty && (v == null || v < 1 || v > 90)) {
            say(s.t('set_d_rule'));
            return;
          }
          unawaited(
            save('depositSettingsSave', {
              'deposits_enabled': _on,
              'balance_due_days': v,
            }),
          );
        }),
      ],
    );
  }
}

// ── Interrupteur simple (annulation, alertes favoris) ──
class _SimpleSwitch extends StatefulWidget {
  const _SimpleSwitch({
    required this.poll,
    required this.get,
    required this.save,
    required this.label,
    required this.hint,
  });
  final bool poll;
  final String get;
  final String save;
  final String label;
  final String hint;
  @override
  State<_SimpleSwitch> createState() => _SimpleSwitchState();
}

class _SimpleSwitchState extends _Base<_SimpleSwitch> {
  @override
  String get getFn => widget.get;
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {}

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    return SwitchListTile(
      key: const Key('set-y-switch'),
      contentPadding: EdgeInsets.zero,
      title: Text(s.t(widget.label)),
      subtitle: Text(s.t(widget.hint)),
      value: d['enabled'] == true,
      onChanged: d['can_edit'] == true && !saving
          ? (v) => unawaited(save(widget.save, {'enabled': v}))
          : null,
    );
  }
}

// ── Abonnements ──
const kRhythms = ['week', '2weeks', 'month', '2months', '3months'];

class _Subscriptions extends StatefulWidget {
  const _Subscriptions({required this.poll});
  final bool poll;
  @override
  State<_Subscriptions> createState() => _SubscriptionsState();
}

class _SubscriptionsState extends _Base<_Subscriptions> {
  bool _on = false;
  final Set<String> _rhythms = {};
  final Set<String> _products = {};
  @override
  String get getFn => 'subscriptionSettingsGet';
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {
    _on = d['enabled'] == true;
    _rhythms
      ..clear()
      ..addAll([for (final r in (d['rhythms'] as List? ?? const [])) '$r']);
    _products
      ..clear()
      ..addAll([
        for (final p in jsonList(d['products']))
          if (p['subscribable'] == true) '${p['id']}',
      ]);
    c('discount').text = _t(d['discount_pct']);
    c('remind').text = _t(d['remind_days']);
    c('grace').text = _t(d['grace_days']);
  }

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final e = d['can_edit'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('set-y-subs'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_x_subsOn')),
          value: _on,
          onChanged: e
              ? (v) => setState(() {
                  _on = v;
                  changed = true;
                })
              : null,
        ),
        Text(
          s.t('set_x_rhythms'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final r in kRhythms)
              FilterChip(
                label: Text(s.t('set_x_r_$r')),
                selected: _rhythms.contains(r),
                onSelected: e
                    ? (v) => setState(() {
                        v ? _rhythms.add(r) : _rhythms.remove(r);
                        changed = true;
                      })
                    : null,
              ),
          ],
        ),
        numField(
          'discount',
          s.t('set_x_discount'),
          e,
          unit: '%',
          hint: '0 – 50',
        ),
        numField(
          'remind',
          s.t('set_x_remind'),
          e,
          unit: s.t('set_days'),
          hint: '1 – 14',
        ),
        numField(
          'grace',
          s.t('set_x_grace'),
          e,
          unit: s.t('set_days'),
          hint: '1 – 30',
        ),
        const SizedBox(height: 8),
        Text(
          s.t('set_x_subProducts'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final p in jsonList(d['products']))
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _products.contains('${p['id']}'),
            title: Text('${p['name'] ?? ''}'),
            onChanged: e
                ? (v) => setState(() {
                    v == true
                        ? _products.add('${p['id']}')
                        : _products.remove('${p['id']}');
                    changed = true;
                  })
                : null,
          ),
        saveButton(e, () {
          final disc = numOf('discount');
          final rem = intOf('remind');
          final gr = intOf('grace');
          if (disc == null ||
              disc < 0 ||
              disc > 50 ||
              rem == null ||
              rem < 1 ||
              rem > 14 ||
              gr == null ||
              gr < 1 ||
              gr > 30 ||
              (_on && _rhythms.isEmpty)) {
            say(s.t('set_x_subsRule'));
            return;
          }
          unawaited(
            save('subscriptionSettingsSave', {
              'enabled': _on,
              'rhythms': [
                for (final r in kRhythms)
                  if (_rhythms.contains(r)) r,
              ],
              'discount_pct': disc,
              'remind_days': rem,
              'grace_days': gr,
              'product_ids': _products.toList(),
            }),
          );
        }),
      ],
    );
  }
}

// ── Fidélité ──
class _Loyalty extends StatefulWidget {
  const _Loyalty({required this.poll});
  final bool poll;
  @override
  State<_Loyalty> createState() => _LoyaltyState();
}

class _LoyaltyState extends _Base<_Loyalty> {
  bool _on = false;
  bool _vouchers = false;
  bool _hasRules = false;
  List<String> _levelKeys = [];

  @override
  String get getFn => 'loyaltySettingsGet';
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {
    _on = d['enabled'] == true;
    _vouchers = d['vouchers'] == true;
    final r = jsonMap(d['rules']);
    _hasRules = d['rules'] != null;
    c('per_1000').text = _t(r['per_1000']);
    c('formation_per_1000').text = _t(r['formation_per_1000']);
    final red = jsonMap(r['redeem']);
    for (final k in ['points', 'voucher_xof', 'min_points', 'voucher_days']) {
      c('r_$k').text = _t(red[k]);
    }
    final levels = jsonList(r['levels']);
    _levelKeys = [for (final l in levels) '${l['key']}'];
    for (final l in levels) {
      c('l_${l['key']}_name').text = _t(l['name']);
      c('l_${l['key']}_min').text = _t(l['min']);
      c('l_${l['key']}_mult').text = _t(l['multiplier']);
    }
  }

  void _addLevel() {
    var n = _levelKeys.length + 1;
    while (_levelKeys.contains('niveau_$n')) {
      n++;
    }
    final k = 'niveau_$n';
    setState(() {
      _levelKeys = [..._levelKeys, k];
      c('l_${k}_mult').text = '1';
      changed = true;
    });
  }

  Map<String, dynamic>? _rules() {
    final per = numOf('per_1000');
    final fper = numOf('formation_per_1000');
    if (per == null ||
        per < 0 ||
        per > 1000 ||
        fper == null ||
        fper < 0 ||
        fper > 1000) {
      return null;
    }
    final levels = <Map<String, dynamic>>[];
    num prev = -1;
    for (final k in _levelKeys) {
      final min = numOf('l_${k}_min');
      final mult = numOf('l_${k}_mult');
      final name = c('l_${k}_name').text.trim();
      if (min == null ||
          min < 0 ||
          min > 10000000 ||
          mult == null ||
          mult < 1 ||
          mult > 5 ||
          name.length > 40) {
        return null;
      }
      if (levels.isEmpty ? min != 0 : min <= prev) return null;
      prev = min;
      levels.add({'key': k, 'name': name, 'min': min, 'multiplier': mult});
    }
    if (levels.isEmpty || levels.length > 6) return null;
    int? i(String k, int lo, int hi) {
      final v = intOf(k);
      return v == null || v < lo || v > hi ? null : v;
    }

    final pts = i('r_points', 1, 100000);
    final vx = i('r_voucher_xof', 100, 1000000);
    final mp = i('r_min_points', 1, 1000000);
    final vd = i('r_voucher_days', 1, 730);
    if (pts == null || vx == null || mp == null || vd == null) return null;
    return {
      'per_1000': per,
      'formation_per_1000': fper,
      'levels': levels,
      'redeem': {
        'points': pts,
        'voucher_xof': vx,
        'min_points': mp,
        'voucher_days': vd,
      },
    };
  }

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final e = d['can_edit'] == true;
    void flip(void Function() f) => setState(() {
      f();
      changed = true;
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('set-y-loyalty'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_x_loyaltyOn')),
          value: _on,
          onChanged: e ? (v) => flip(() => _on = v) : null,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_x_vouchersOn')),
          value: _vouchers,
          onChanged: e ? (v) => flip(() => _vouchers = v) : null,
        ),
        numField(
          'per_1000',
          s.t('set_x_per1000'),
          e,
          hint: s.t('set_x_per1000Hint'),
        ),
        numField('formation_per_1000', s.t('set_x_fper1000'), e),
        const Divider(height: 24),
        Text(s.t('set_x_levels'), style: t.titleSmall),
        Text(s.t('set_x_levelsHint'), style: t.bodySmall),
        for (final k in _levelKeys)
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: c('l_${k}_name'),
                  enabled: e,
                  decoration: InputDecoration(
                    labelText: s.t('set_x_levelName'),
                  ),
                  onChanged: (_) => touch(),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: numField('l_${k}_min', s.t('set_x_levelMin'), e),
              ),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: numField('l_${k}_mult', '×', e)),
              if (e && _levelKeys.length > 1)
                IconButton(
                  tooltip: S.of(context).t('remove'),
                  onPressed: () =>
                      flip(() => _levelKeys = [..._levelKeys]..remove(k)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
            ],
          ),
        if (e && _levelKeys.length < 6)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addLevel,
              icon: const Icon(Icons.add),
              label: Text(s.t('set_x_addLevel')),
            ),
          ),
        const Divider(height: 24),
        Text(s.t('set_x_redeem'), style: t.titleSmall),
        numField('r_points', s.t('set_x_rPoints'), e),
        numField('r_voucher_xof', s.t('set_x_rVoucher'), e, unit: 'FCFA'),
        numField('r_min_points', s.t('set_x_rMin'), e),
        numField(
          'r_voucher_days',
          s.t('set_x_rDays'),
          e,
          unit: s.t('set_days'),
        ),
        saveButton(e, () {
          final rules = _rules();
          if (rules == null && (_hasRules || _levelKeys.isNotEmpty)) {
            say(s.t('set_x_loyaltyRule'));
            return;
          }
          unawaited(
            save('loyaltySettingsSave', {
              'enabled': _on,
              'vouchers': _vouchers,
              'rules': ?rules,
            }),
          );
        }),
      ],
    );
  }
}

// ── Suppression de compte ──
class _Deletion extends StatefulWidget {
  const _Deletion({required this.poll});
  final bool poll;
  @override
  State<_Deletion> createState() => _DeletionState();
}

class _DeletionState extends _Base<_Deletion> {
  @override
  String get getFn => 'accountDeletionAdmin';
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {}

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final reqs = jsonList(d['requests']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('set-y-deletion'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_x_deletionOn')),
          subtitle: Text(s.t('set_x_deletionHint')),
          value: d['enabled'] == true,
          onChanged: saving
              ? null
              : (v) => unawaited(
                  save('accountDeletionSettingsSave', {'enabled': v}),
                ),
        ),
        const Divider(height: 24),
        Text(
          s.t('set_x_requests'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (reqs.isEmpty)
          Text(
            s.t('set_x_noRequests'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        for (final r in reqs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${r['email'] ?? '—'}'),
            subtitle: Text(
              [
                dateTime(
                  context,
                  DateTime.tryParse('${r['requested_at'] ?? ''}'),
                ),
                if (s.has('set_x_st_${r['status']}'))
                  s.t('set_x_st_${r['status']}'),
                if ('${r['reason'] ?? ''}'.isNotEmpty) '${r['reason']}',
              ].join(' · '),
            ),
            trailing: r['status'] == 'requested'
                ? OutlinedButton(
                    onPressed: saving
                        ? null
                        : () => unawaited(
                            save('accountDeletionCancel', {'id': r['id']}),
                          ),
                    child: Text(s.t('set_x_cancelRequest')),
                  )
                : null,
          ),
      ],
    );
  }
}

// ── Taux de TVA ──
class _Vat extends StatefulWidget {
  const _Vat({required this.poll});
  final bool poll;
  @override
  State<_Vat> createState() => _VatState();
}

class _VatState extends _Base<_Vat> {
  bool _delivery = false;
  @override
  String get getFn => 'taxSettings';
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {
    c('vat').text = _t(d['vat_rate_percent']);
    _delivery = d['delivery_vat_enabled'] == true;
  }

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d['fiscal_regime'] != 'tva')
          Text(
            s.t('set_x_vatOnlyTva'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        numField('vat', s.t('set_x_vatRate'), true, unit: '%', hint: '0 – 100'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_x_vatDelivery')),
          value: _delivery,
          onChanged: (v) => setState(() {
            _delivery = v;
            changed = true;
          }),
        ),
        saveButton(true, () {
          final v = numOf('vat');
          if (v == null || v < 0 || v > 100) {
            say(s.t('set_d_rule'));
            return;
          }
          unawaited(
            save('taxSettingsSave', {
              'vat_rate_percent': v,
              'delivery_vat_enabled': _delivery,
            }),
          );
        }),
      ],
    );
  }
}

// ── AIB ──
class _Aib extends StatefulWidget {
  const _Aib({required this.poll});
  final bool poll;
  @override
  State<_Aib> createState() => _AibState();
}

class _AibState extends _Base<_Aib> {
  @override
  String get getFn => 'aibSettings';
  @override
  bool get poll => widget.poll;
  @override
  void fill(Map<String, dynamic> d) {
    c('ifu').text = _t(d['aib_rate_ifu_percent']);
    c('noifu').text = _t(d['aib_rate_no_ifu_percent']);
  }

  num? _rate(String k) {
    final t = c(k).text.trim();
    if (t.isEmpty) return null;
    final v = numOf(k);
    if (v == null ||
        v <= 0 ||
        v > 20 ||
        ((v * 100).round() - v * 100).abs() > 1e-9) {
      throw RangeError(k);
    }
    return v;
  }

  @override
  Widget content(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.t('set_x_aibHint'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        numField('ifu', s.t('set_x_aibIfu'), true, unit: '%'),
        numField('noifu', s.t('set_x_aibNoIfu'), true, unit: '%'),
        saveButton(true, () {
          try {
            unawaited(
              save('aibSettingsSave', {
                'aib_rate_ifu_percent': _rate('ifu'),
                'aib_rate_no_ifu_percent': _rate('noifu'),
              }),
            );
          } on RangeError {
            say(s.t('set_x_aibRule'));
          }
        }),
      ],
    );
  }
}
