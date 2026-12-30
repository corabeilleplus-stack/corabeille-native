// Réglages › Ventes et Réglages › Entreprise dans l'application (propriétaire, 09/12/2026,
// deuxième vague). Mêmes fonctions que ManagementSettings du site : getManagementSettings (le
// serveur n'envoie à la boutique que ses réglages, en lecture), saveManagementSettings (seules les
// clés de la rubrique sont envoyées), saveDeliveryZone (zones : administration seule).
// Identité confirmée avant chaque changement ; le serveur inscrit l'auteur (reg_save_settings).
import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../core/identity.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'identity_check.dart' show IdentityAdminScreen;
import 'settings_extras.dart';
import 'staff_settings.dart';
import '../core/json.dart';
import '../ui/reason_dialog.dart';
import '../ui/sectioned_list.dart';

const _salesInts = {
  'reservation_minutes': (5, 1440),
  'guest_max_pending': (1, 20),
};
const _salesNullableInts = {
  'default_deposit_percent': (1, 99),
  'escrow_refund_days': (1, 90),
  'guest_max_subtotal_xof': (1, 100000000),
  'guest_max_items': (1, 100),
};
const _salesBools = [
  'delivery_own_team',
  'delivery_carrier',
  'delivery_pickup',
  'guest_checkout_enabled',
];
const _companyTexts = {
  'company_name': 200,
  'company_rccm': 100,
  'company_address': 500,
  'company_phone': 50,
};

class ManagementSettingsView extends StatefulWidget {
  const ManagementSettingsView({
    super.key,
    required this.section,
    required this.poll,
  });

  /// 'ventes' ou 'entreprise'.
  final String section;
  final bool poll;
  @override
  State<ManagementSettingsView> createState() => _ManagementSettingsViewState();
}

class _ManagementSettingsViewState extends State<ManagementSettingsView>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? _data;
  Map<String, dynamic> _form = {};
  Object? _error;
  bool _dirty = false;
  bool _saving = false;
  final Map<String, TextEditingController> _c = {};

  bool get _sales => widget.section == 'ventes';

  @override
  bool get dirty => _dirty || _saving;
  @override
  bool get pollEnabled => widget.poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => startLive());
  }

  @override
  void dispose() {
    stopLive();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String k) =>
      _c.putIfAbsent(k, TextEditingController.new);

  @override
  Future<void> reload() async {
    try {
      final d = jsonMap(
        await AppScope.of(context).api.fn('getManagementSettings', {}),
      );
      if (!mounted || _dirty) return;
      final st = jsonMap(d['settings']);
      setState(() {
        _data = d;
        _form = Map<String, dynamic>.from(st);
        for (final k in [
          ..._salesInts.keys,
          ..._salesNullableInts.keys,
          'pickup_address',
          ..._companyTexts.keys,
          'company_ifu',
        ]) {
          _ctl(k).text = st[k] == null ? '' : '${st[k]}';
        }
        _error = null;
      });
    } catch (e) {
      if (mounted && _data == null) setState(() => _error = e);
    }
  }

  void _set(String k, dynamic v) => setState(() {
    _form[k] = v;
    _dirty = true;
  });

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  /// Valeurs de la rubrique, vérifiées avec les mêmes bornes que le serveur ; null = à corriger.
  Map<String, dynamic>? _body() {
    final out = <String, dynamic>{};
    String? text(String k) =>
        _ctl(k).text.trim().isEmpty ? null : _ctl(k).text.trim();
    if (_sales) {
      for (final e in _salesInts.entries) {
        final v = int.tryParse(_ctl(e.key).text.trim());
        if (v == null || v < e.value.$1 || v > e.value.$2) return null;
        out[e.key] = v;
      }
      for (final e in _salesNullableInts.entries) {
        final t = _ctl(e.key).text.trim();
        if (t.isEmpty) {
          out[e.key] = null;
          continue;
        }
        final v = int.tryParse(t);
        if (v == null || v < e.value.$1 || v > e.value.$2) return null;
        out[e.key] = v;
      }
      for (final k in _salesBools) {
        out[k] = _form[k] == true;
      }
      out['pickup_address'] = text('pickup_address');
      out['delivery_fee_mode'] = _form['delivery_fee_mode'] ?? 'none';
      out['delivery_fee_paid_at'] = _form['delivery_fee_paid_at'] ?? 'delivery';
    } else {
      out['fiscal_regime'] = _form['fiscal_regime'] ?? 'undefined';
      out['default_price_mode'] = _form['default_price_mode'] ?? 'ttc';
      out['price_display'] = _form['price_display'] ?? 'as_entered';
      out['aib_enabled'] = _form['aib_enabled'] == true;
      out['emcf_mode'] = _form['emcf_mode'] ?? 'off';
      for (final e in _companyTexts.entries) {
        final v = text(e.key);
        if (v != null && v.length > e.value) return null;
        out[e.key] = v;
      }
      final ifu = _ctl('company_ifu').text.trim();
      if (ifu.isNotEmpty && !RegExp(r'^\d{13}$').hasMatch(ifu)) return null;
      out['company_ifu'] = ifu.isEmpty ? null : ifu;
    }
    return out;
  }

  Future<void> _save() async {
    final s = S.of(context);
    final body = _body();
    if (body == null) {
      _say(s.t(_sales ? 'set_v_rule' : 'set_e_rule'));
      return;
    }
    setState(() => _saving = true);
    final ok = await saveWithIdentity(context, 'saveManagementSettings', body);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) unawaited(reload());
  }

  Future<void> _zone(Map<String, dynamic> body) async {
    setState(() => _saving = true);
    final ok = await saveWithIdentity(context, 'saveDeliveryZone', body);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) unawaited(reload());
  }

  Future<void> _newZone() async {
    final v = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _ZoneDialog(),
    );
    if (v != null) await _zone(v);
  }

  Widget _num(String k, String label, bool e, {String? unit, String? hint}) =>
      TextField(
        key: Key('set-m-$k'),
        controller: _ctl(k),
        enabled: e,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
          suffixText: unit,
          helperText: hint,
        ),
        onChanged: (_) => setState(() => _dirty = true),
      );

  Widget _text(
    String k,
    String label,
    bool e, {
    int max = 500,
    TextInputType? type,
  }) => TextField(
    key: Key('set-m-$k'),
    controller: _ctl(k),
    enabled: e,
    maxLength: max,
    keyboardType: type,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() => _dirty = true),
  );

  Widget _toggle(String k, String label, bool e) => SwitchListTile(
    key: Key('set-m-$k'),
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: _form[k] == true,
    onChanged: e ? (v) => _set(k, v) : null,
  );

  Widget _choice(
    String k,
    String label,
    List<String> values,
    bool e,
    String Function(String) name,
  ) => DropdownButtonFormField<String>(
    isExpanded: true,
    key: Key('set-m-$k'),
    initialValue: values.contains(_form[k]) ? '${_form[k]}' : values.first,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final v in values) DropdownMenuItem(value: v, child: Text(name(v))),
    ],
    onChanged: e ? (v) => _set(k, v) : null,
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final e = d['can_edit'] == true;
    final admin = d['scope'] != 'shop';
    final children = <Widget>[if (!e) readOnlyNote(context)];
    if (_sales) {
      final zones = jsonList(d['zones']);
      final zoneEdit = d['can_edit_zones'] == true;
      children.addAll([
        Text(s.t('set_v_sales'), style: t.titleMedium),
        _num(
          'reservation_minutes',
          s.t('set_v_resa'),
          e,
          unit: 'min',
          hint: '5 – 1440',
        ),
        _num(
          'default_deposit_percent',
          s.t('set_v_deposit'),
          e,
          unit: '%',
          hint: s.t('set_v_depositHint'),
        ),
        _num(
          'escrow_refund_days',
          s.t('set_v_escrow'),
          e,
          unit: s.t('set_days'),
          hint: s.t('set_v_escrowHint'),
        ),
        const Divider(height: 28),
        Text(s.t('set_v_delivery'), style: t.titleMedium),
        _toggle('delivery_own_team', s.t('set_v_own'), e),
        _toggle('delivery_carrier', s.t('set_v_carrier'), e),
        _toggle('delivery_pickup', s.t('set_v_pickup'), e),
        if (_form['delivery_pickup'] == true)
          _text('pickup_address', s.t('set_v_pickupAddr'), e),
        _choice(
          'delivery_fee_mode',
          s.t('set_v_feeMode'),
          const ['none', 'zone', 'manual'],
          e,
          (v) => s.t('set_v_fee_$v'),
        ),
        if ((_form['delivery_fee_mode'] ?? 'none') != 'none')
          _choice(
            'delivery_fee_paid_at',
            s.t('set_v_feeAt'),
            const ['delivery', 'order'],
            e,
            (v) => s.t('set_v_at_$v'),
          ),
        const SizedBox(height: 12),
        Text(s.t('set_v_zones'), style: t.titleSmall),
        for (final z in zones)
          ListTile(
            key: Key('set-z-${z['id']}'),
            contentPadding: EdgeInsets.zero,
            title: Text('${z['name'] ?? ''}'),
            subtitle: Text(fcfa(context, (z['fee_xof'] as num?)?.toInt())),
            trailing: zoneEdit
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: z['active'] == true,
                        onChanged: _saving
                            ? null
                            : (v) => _zone({'id': z['id'], 'active': v}),
                      ),
                      IconButton(
                        tooltip: s.t('n_delete'),
                        onPressed: _saving
                            ? null
                            : () => _zone({'id': z['id'], 'delete': true}),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  )
                : Text(z['active'] == true ? '' : s.t('set_off')),
          ),
        if (zoneEdit)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('set-z-new'),
              onPressed: _saving ? null : _newZone,
              icon: const Icon(Icons.add),
              label: Text(s.t('set_v_newZone')),
            ),
          ),
        const Divider(height: 28),
        Text(s.t('set_v_guest'), style: t.titleMedium),
        _toggle('guest_checkout_enabled', s.t('set_v_guestOn'), e),
        if (_form['guest_checkout_enabled'] == true) ...[
          _num(
            'guest_max_subtotal_xof',
            s.t('set_v_guestTotal'),
            e,
            unit: 'FCFA',
          ),
          _num('guest_max_items', s.t('set_v_guestItems'), e),
          _num(
            'guest_max_pending',
            s.t('set_v_guestPending'),
            e,
            hint: '1 – 20',
          ),
        ] else
          Offstage(
            child: _num('guest_max_pending', s.t('set_v_guestPending'), e),
          ),
      ]);
    } else {
      final regime = '${_form['fiscal_regime'] ?? 'undefined'}';
      children.addAll([
        Text(s.t('set_e_tax'), style: t.titleMedium),
        _choice(
          'fiscal_regime',
          s.t('set_e_regime'),
          const ['undefined', 'tps', 'tva'],
          e,
          (v) => s.t('set_e_r_$v'),
        ),
        if (regime != 'undefined') ...[
          _choice(
            'default_price_mode',
            s.t('set_e_priceMode'),
            const ['ttc', 'ht'],
            e,
            (v) => s.t('set_e_pm_$v'),
          ),
          _choice(
            'price_display',
            s.t('set_e_display'),
            const ['as_entered', 'ttc', 'ht_and_ttc'],
            e,
            (v) => s.t('set_e_pd_$v'),
          ),
        ],
        if (regime == 'tva') _toggle('aib_enabled', s.t('set_e_aib'), e),
        const Divider(height: 28),
        Text(s.t('set_e_company'), style: t.titleMedium),
        _text('company_name', s.t('set_e_name'), e, max: 200),
        _text(
          'company_ifu',
          s.t('set_e_ifu'),
          e,
          max: 13,
          type: TextInputType.number,
        ),
        _text('company_rccm', 'RCCM', e, max: 100),
        _text(
          'company_phone',
          s.t('set_e_phone'),
          e,
          max: 50,
          type: TextInputType.phone,
        ),
        _text('company_address', s.t('set_e_address'), e),
        _choice(
          'emcf_mode',
          s.t('set_e_emcf'),
          const ['off', 'test', 'production'],
          e,
          (v) => s.t('set_e_emcf_$v'),
        ),
      ]);
    }
    children.addAll([
      const SizedBox(height: 16),
      if (e)
        FilledButton(
          key: const Key('set-save'),
          onPressed: _dirty && !_saving ? _save : null,
          child: Text(s.t('save')),
        ),
      const Divider(height: 32),
      SettingsExtrasLinks(
        section: widget.section,
        admin: admin,
        poll: widget.poll,
      ),
      // Étiquetage et photos de profil : dans l'application (10/12/2026).
      if (_sales) ...[const SizedBox(height: 8), const LabelingCard()],
      if (_sales && admin) ...[const SizedBox(height: 8), const ProfilePhotosCard()],
      // Vérification d'identité par API (Didit, 0239) : administrateur (revérifié par le serveur).
      if (!_sales && admin) ...[
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            key: const Key('open-identity-admin'),
            leading: const Icon(Icons.verified_user_outlined),
            title: Text(S.of(context).t('idc_adminTitle')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const IdentityAdminScreen()),
            ),
          ),
        ),
      ],
    ]);
    return SectionedList(children: children);
  }
}

class _ZoneDialog extends StatefulWidget {
  const _ZoneDialog();
  @override
  State<_ZoneDialog> createState() => _ZoneDialogState();
}

class _ZoneDialogState extends State<_ZoneDialog> {
  final _name = TextEditingController();
  final _fee = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('set_v_newZone')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('set-z-name'),
            controller: _name,
            maxLength: 120,
            decoration: InputDecoration(labelText: s.t('set_v_zoneName')),
          ),
          TextField(
            key: const Key('set-z-fee'),
            controller: _fee,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: s.t('set_v_zoneFee'),
              suffixText: 'FCFA',
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('set-z-ok'),
          onPressed: () {
            final fee = int.tryParse(_fee.text.trim());
            if (_name.text.trim().length < 2 ||
                fee == null ||
                fee < 0 ||
                fee > 10000000) {
              setState(() => _error = s.t('set_v_zoneRule'));
              return;
            }
            Navigator.pop(context, {'name': _name.text.trim(), 'fee_xof': fee});
          },
          child: Text(s.t('save')),
        ),
      ],
    );
  }
}

/// Étiquetage (logiciel d'impression) : activer, clés des logiciels (créer : montrée une seule
/// fois ; révoquer), derniers lots imprimés. Mêmes fonctions que le site : labelingSettings,
/// labelingSave, labelingClientCreate, labelingClientRevoke (administration pour modifier).
class LabelingCard extends StatefulWidget {
  const LabelingCard({super.key});
  @override
  State<LabelingCard> createState() => _LabelingCardState();
}

class _LabelingCardState extends State<LabelingCard> {
  Map<String, dynamic>? _d;
  bool _started = false;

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
      final d = jsonMap(await AppScope.of(context).api.fn('labelingSettings'));
      if (mounted) setState(() => _d = d);
    } catch (_) {
      if (mounted) setState(() => _d = const {});
    }
  }

  Future<dynamic> _run(String fn, Map<String, dynamic> body) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmIdentity(context) || !mounted) return null;
    try {
      final r = await AppScope.of(context).api.fn(fn, body);
      await _load();
      return r ?? true;
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      return null;
    }
  }

  Future<void> _newKey() async {
    final s = S.of(context);
    final c = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('lab_newKey'), label: s.t('lab_software'), keyPrefix: 'lab'),
    );
    if (c == null || !mounted) return;
    final r = jsonMap(await _run('labelingClientCreate', {'name': c}));
    final key = '${r['key'] ?? ''}';
    if (key.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.t('lab_keyTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [SelectableText(key), const SizedBox(height: 8), Text(s.t('lab_keyOnce'))],
        ),
        actions: [
          TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: key)), child: Text(s.t('ta_copy'))),
          FilledButton(onPressed: () => Navigator.pop(d), child: Text(s.t('close'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    if (d['ready'] == false || d.isEmpty) return const SizedBox.shrink();
    final admin = d['can_switch'] == true;
    final clients = jsonList(d['clients']).where((c) => c['revoked_at'] == null).toList();
    return Card(
      key: const Key('labeling-card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const Key('lab-enabled'),
              contentPadding: EdgeInsets.zero,
              value: d['enabled'] == true,
              title: Text(s.t('lab_title')),
              subtitle: Text(s.t('lab_help')),
              onChanged: admin ? (v) => _run('labelingSave', {'enabled': v}) : null,
            ),
            if (admin && d['enabled'] == true) ...[
              for (final c in clients)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.vpn_key_outlined),
                  title: Text('${c['name'] ?? ''}'),
                  subtitle: Text(s.t('lab_hint', {'hint': '${c['key_hint'] ?? ''}'})),
                  trailing: IconButton(
                    key: Key('lab-revoke-${c['id']}'),
                    tooltip: s.t('lab_revoke'),
                    icon: const Icon(Icons.block),
                    onPressed: () => _run('labelingClientRevoke', {'id': c['id']}),
                  ),
                ),
              TextButton.icon(
                key: const Key('lab-new'),
                onPressed: _newKey,
                icon: const Icon(Icons.add),
                label: Text(s.t('lab_newKey')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Photos de profil encore hébergées ailleurs : copie par lots de 10 dans notre stockage
/// (profilePhotosState, profilePhotosCopy ; administration).
class ProfilePhotosCard extends StatefulWidget {
  const ProfilePhotosCard({super.key});
  @override
  State<ProfilePhotosCard> createState() => _ProfilePhotosCardState();
}

class _ProfilePhotosCardState extends State<ProfilePhotosCard> {
  int? _remaining;
  bool _busy = false;
  String? _msg;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      AppScope.of(context).api.fn('profilePhotosState').then((r) {
        if (mounted) setState(() => _remaining = asInt(jsonMap(r)['remaining']));
      }, onError: (_) {});
    }
  }

  Future<void> _copy({bool clear = false}) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('profilePhotosCopy', {'limit': 10, 'clear_failed': clear}));
      if (mounted) {
        setState(() {
          _remaining = asInt(r['remaining']);
          _msg = s.t('ph_done', {
            'copied': '${asInt(r['copied'])}',
            'failed': '${(r['failed'] as List? ?? const []).length}',
            'cleared': '${asInt(r['cleared'])}',
          });
        });
      }
    } catch (e) {
      if (mounted) setState(() => _msg = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final n = _remaining;
    if (n == null || (n == 0 && _msg == null)) return const SizedBox.shrink();
    return Card(
      key: const Key('photos-card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('ph_title'), style: Theme.of(context).textTheme.titleSmall),
            Text(s.t('ph_remaining', {'n': '$n'})),
            if (_msg != null) Text(_msg!, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  key: const Key('ph-copy'),
                  onPressed: _busy || n == 0 ? null : _copy,
                  child: Text(s.t('ph_copy')),
                ),
                TextButton(
                  onPressed: _busy || n == 0 ? null : () => _copy(clear: true),
                  child: Text(s.t('ph_clear')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
