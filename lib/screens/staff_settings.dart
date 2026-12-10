// Réglages de l'équipe dans l'application (propriétaire, 09/12/2026 : « tout doit être synchronisé
// en temps réel, avec enregistrement réel de l'identité pour éviter le piratage ; seules les
// rubriques les plus sensibles ouvrent le site, et seulement pour l'administrateur »).
// Mêmes catégories et mêmes rôles que /admin/reglages du site (settingsCatalog.js) et mêmes
// fonctions du serveur. Chaque enregistrement : confirmation d'identité sur le téléphone
// (empreinte, visage ou code), puis le serveur vérifie la session, la sécurité de l'équipe et le
// rôle, et inscrit l'auteur dans l'historique des réglages. Les écrans se relisent toutes les
// 20 s et au retour dans l'application (sauf pendant une saisie), pour rester à jour avec le site.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/identity.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'settings_delivery.dart';
import 'settings_management.dart';
import 'settings_more.dart';
import 'staff_space.dart' show openOnSite;

Map<String, dynamic> jsonMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> jsonList(dynamic v) => [
  for (final x in (v as List? ?? const [])) jsonMap(x),
];

enum SettingsKind { native, sensitive, later }

class SettingsCategory {
  const SettingsCategory(
    this.key,
    this.icon,
    this.roles,
    this.kind, {
    this.platform = false,
  });
  final String key;
  final IconData icon;
  final Set<String> roles;
  final SettingsKind kind;
  final bool platform;
}

const _admin = {'admin'};

/// Même liste que settingsCatalog.js du site.
const kSettingsCategories = [
  SettingsCategory('entreprise', Icons.business, _admin, SettingsKind.native),
  SettingsCategory('ventes', Icons.point_of_sale, {
    'admin',
    'shop_manager',
  }, SettingsKind.native),
  SettingsCategory('commandes', Icons.receipt_long, {
    'admin',
    'shop_manager',
  }, SettingsKind.native),
  SettingsCategory('livraison', Icons.local_shipping, {
    'admin',
    'shop_manager',
    'operations_manager',
  }, SettingsKind.native),
  SettingsCategory(
    'finances',
    Icons.account_balance,
    _admin,
    SettingsKind.native,
  ),
  SettingsCategory(
    'producteurs',
    Icons.agriculture,
    _admin,
    SettingsKind.native,
  ),
  SettingsCategory('terrain', Icons.groups, {
    'admin',
    'operations_manager',
  }, SettingsKind.native),
  SettingsCategory('directs', Icons.sensors, {
    'admin',
    'academic_manager',
    'commercial_manager',
    'marketing_manager',
  }, SettingsKind.native),
  SettingsCategory(
    'communication',
    Icons.campaign,
    _admin,
    SettingsKind.native,
  ),
  SettingsCategory(
    'modules',
    Icons.extension,
    _admin,
    SettingsKind.native,
    platform: true,
  ),
  SettingsCategory(
    'comptes',
    Icons.manage_accounts,
    _admin,
    SettingsKind.sensitive,
    platform: true,
  ),
  SettingsCategory(
    'securite',
    Icons.shield,
    _admin,
    SettingsKind.sensitive,
    platform: true,
  ),
  SettingsCategory(
    'ia',
    Icons.auto_awesome,
    _admin,
    SettingsKind.native,
    platform: true,
  ),
  SettingsCategory(
    'services',
    Icons.monitor_heart,
    _admin,
    SettingsKind.native,
    platform: true,
  ),
  SettingsCategory(
    'historique',
    Icons.history,
    _admin,
    SettingsKind.native,
    platform: true,
  ),
];

/// Rôles qui voient au moins une catégorie (tuile de l'espace équipe).
final kSettingsRoles = {for (final c in kSettingsCategories) ...c.roles};

List<SettingsCategory> settingsFor(String role) => [
  for (final c in kSettingsCategories)
    if (c.roles.contains(role)) c,
];

/// Lien du site pour une catégorie (administration seule).
String siteSettingsPath(String key) => '/admin/reglages?s=$key';

// ───────────────────────────── Centre ─────────────────────────────

class SettingsCenterScreen extends StatefulWidget {
  const SettingsCenterScreen({super.key});
  @override
  State<SettingsCenterScreen> createState() => _SettingsCenterScreenState();
}

class _SettingsCenterScreenState extends State<SettingsCenterScreen> {
  String? _role;
  Object? _error;
  bool _started = false;
  final _q = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final me = await AppScope.of(context).api.me();
      if (mounted) setState(() => _role = me.role);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _openCat(SettingsCategory c) =>
      context.push('/equipe/reglages/${c.key}');

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final role = _role;
    final q = _q.text.trim().toLowerCase();
    final all = role == null ? const <SettingsCategory>[] : settingsFor(role);
    final list = [
      for (final c in all)
        if (q.isEmpty ||
            s.t('set_${c.key}').toLowerCase().contains(q) ||
            s.t('set_${c.key}_d').toLowerCase().contains(q))
          c,
    ];
    Widget block(List<SettingsCategory> items, String? title) => items.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              Card(
                child: Column(
                  children: [
                    for (final c in items)
                      ListTile(
                        key: Key('set-cat-${c.key}'),
                        leading: Icon(c.icon, color: Brand.gold),
                        title: Text(s.t('set_${c.key}')),
                        subtitle: Text(
                          s.t('set_${c.key}_d'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Icon(
                          c.kind == SettingsKind.sensitive
                              ? Icons.open_in_new
                              : Icons.chevron_right,
                        ),
                        onTap: () => _openCat(c),
                      ),
                  ],
                ),
              ),
            ],
          );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('set_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : role == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  s.t('set_intro'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _q,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: s.t('set_search'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (all.isEmpty)
                  EmptyState(s.t('set_none'), icon: Icons.settings_outlined),
                block([
                  for (final c in list)
                    if (!c.platform) c,
                ], list.any((c) => c.platform) ? s.t('set_work') : null),
                block([
                  for (final c in list)
                    if (c.platform) c,
                ], s.t('set_platform')),
              ],
            ),
    );
  }
}

// ───────────────────────────── Catégorie ─────────────────────────────

class SettingsSectionScreen extends StatelessWidget {
  const SettingsSectionScreen({
    super.key,
    required this.sectionKey,
    this.poll = true,
  });
  final String sectionKey;
  final bool poll;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cat = kSettingsCategories
        .where((c) => c.key == sectionKey)
        .firstOrNull;
    if (cat == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(s.t('set_none'), icon: Icons.settings),
      );
    }
    final Widget body = switch (sectionKey) {
      'terrain' => _FieldSettings(poll: poll),
      'livraison' => DeliverySettings(poll: poll),
      'ventes' => ManagementSettingsView(section: 'ventes', poll: poll),
      'entreprise' => ManagementSettingsView(section: 'entreprise', poll: poll),
      'producteurs' => ProducerSettings(poll: poll),
      'communication' => CommunicationSettings(poll: poll),
      'directs' => LiveSettings(poll: poll),
      'commandes' => _OrderSettings(poll: poll),
      'finances' => const _FinanceLink(),
      'modules' => _ModuleSettings(poll: poll),
      'ia' => _AiSettings(poll: poll),
      'services' => _ServiceHealth(poll: poll),
      'historique' => _History(poll: poll),
      _ => _OnSite(cat: cat),
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.t('set_$sectionKey'))),
      body: body,
    );
  }
}

/// Rubrique sensible ou pas encore dans l'application : le site, et seulement pour l'administration.
class _OnSite extends StatefulWidget {
  const _OnSite({required this.cat});
  final SettingsCategory cat;
  @override
  State<_OnSite> createState() => _OnSiteState();
}

class _OnSiteState extends State<_OnSite> {
  bool? _admin;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final me = await AppScope.of(context).api.me();
          if (mounted) setState(() => _admin = me.role == 'admin');
        } catch (_) {
          if (mounted) setState(() => _admin = false);
        }
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final sensitive = widget.cat.kind == SettingsKind.sensitive;
    if (_admin == null) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Icon(
          sensitive ? Icons.shield_outlined : Icons.construction,
          size: 48,
          color: Brand.gold,
        ),
        const SizedBox(height: 12),
        Text(s.t('set_${widget.cat.key}_d'), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Text(
          sensitive ? s.t('set_sensitive') : s.t('set_later'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        if (_admin == true)
          FilledButton.icon(
            key: const Key('set-site'),
            onPressed: () async {
              if (await confirmIdentity(context)) {
                await openOnSite(siteSettingsPath(widget.cat.key));
              }
            },
            icon: const Icon(Icons.open_in_new),
            label: Text(s.t('openOnSite')),
          )
        else
          Text(s.t('set_adminOnlySite'), textAlign: TextAlign.center),
      ],
    );
  }
}

/// Relecture régulière (20 s) et au retour dans l'application, sauf pendant une saisie.
mixin LiveReload<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  Timer? _liveTimer;
  bool get dirty;
  bool get pollEnabled;
  Future<void> reload();

  void startLive() {
    WidgetsBinding.instance.addObserver(this);
    unawaited(reload());
    if (pollEnabled) {
      _liveTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!dirty) unawaited(reload());
      });
    }
  }

  void stopLive() {
    _liveTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !dirty) unawaited(reload());
  }
}

/// Enregistre après confirmation d'identité ; rend vrai si le serveur a accepté.
Future<bool> saveWithIdentity(
  BuildContext context,
  String fn,
  Map<String, dynamic> body,
) async {
  final s = S.of(context);
  final api = AppScope.of(context).api;
  final messenger = ScaffoldMessenger.of(context);
  if (!await confirmIdentity(context)) {
    if (context.mounted) Haptics.error(context);
    messenger.showSnackBar(SnackBar(content: Text(s.t('id_refused'))));
    return false;
  }
  try {
    await api.fn(fn, body);
    if (context.mounted) Haptics.success(context);
    messenger.showSnackBar(SnackBar(content: Text(s.t('set_saved'))));
    return true;
  } catch (e) {
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
    return false;
  }
}

Widget readOnlyNote(BuildContext context) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    S.of(context).t('set_readOnly'),
    style: Theme.of(context).textTheme.bodySmall,
  ),
);

// ───────────────────────────── Terrain ─────────────────────────────

const kAlertRoleChoices = [
  'admin',
  'operations_manager',
  'academic_manager',
  'commercial_manager',
  'shop_manager',
  'marketing_manager',
];

class _FieldSettings extends StatefulWidget {
  const _FieldSettings({required this.poll});
  final bool poll;
  @override
  State<_FieldSettings> createState() => _FieldSettingsState();
}

class _FieldSettingsState extends State<_FieldSettings>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? _server;
  bool _canEdit = false;
  Object? _error;
  bool _hours = false;
  List<int> _days = [];
  String? _start;
  String? _end;
  Set<String> _roles = {};
  final _sos = TextEditingController();
  bool _dirty = false;
  bool _saving = false;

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
    _sos.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    try {
      final b = jsonMap(await AppScope.of(context).api.fn('fieldBoard'));
      final st = jsonMap(b['settings']);
      if (!mounted || _dirty) return;
      setState(() {
        _server = st;
        _canEdit = b['can_edit_settings'] == true;
        _hours = st['work_hours_enabled'] == true;
        _days = [
          for (final d in (st['work_days'] as List? ?? const []))
            (d as num).toInt(),
        ]..sort();
        _start = st['work_start'] == null
            ? null
            : '${st['work_start']}'.substring(0, 5);
        _end = st['work_end'] == null
            ? null
            : '${st['work_end']}'.substring(0, 5);
        _roles = {
          for (final r in (st['alert_roles'] as List? ?? const [])) '$r',
        };
        _sos.text = '${st['sos_phone'] ?? ''}';
        _error = null;
      });
    } catch (e) {
      if (mounted && _server == null) setState(() => _error = e);
    }
  }

  void _change(VoidCallback f) => setState(() {
    f();
    _dirty = true;
  });

  Future<void> _pickTime(bool start) async {
    final cur = (start ? _start : _end) ?? (start ? '08:00' : '17:00');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(cur.substring(0, 2)),
        minute: int.parse(cur.substring(3, 5)),
      ),
    );
    if (t == null) return;
    final v =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    _change(() => start ? _start = v : _end = v);
  }

  Future<void> _save() async {
    final s = S.of(context);
    if (_roles.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.t('set_f_rolesRule'))));
      return;
    }
    setState(() => _saving = true);
    final ok = await saveWithIdentity(context, 'fieldSaveSettings', {
      'work_hours_enabled': _hours,
      'work_days': _days,
      'work_start': _start,
      'work_end': _end,
      'sos_phone': _sos.text.trim(),
      'alert_roles': [
        for (final r in kAlertRoleChoices)
          if (_roles.contains(r)) r,
      ],
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) unawaited(reload());
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    if (_server == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final e = _canEdit;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!e) readOnlyNote(context),
        SwitchListTile(
          key: const Key('set-f-hours'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.t('set_f_hours')),
          subtitle: Text(s.t('set_f_hoursHint')),
          value: _hours,
          onChanged: e ? (v) => _change(() => _hours = v) : null,
        ),
        Wrap(
          spacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                key: Key('set-f-day-$d'),
                label: Text(s.t('day_$d')),
                selected: _days.contains(d),
                onSelected: e
                    ? (v) => _change(() {
                        v ? _days.add(d) : _days.remove(d);
                        _days.sort();
                      })
                    : null,
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.t('set_f_start')),
                subtitle: Text(_start ?? '—'),
                onTap: e ? () => _pickTime(true) : null,
              ),
            ),
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.t('set_f_end')),
                subtitle: Text(_end ?? '—'),
                onTap: e ? () => _pickTime(false) : null,
              ),
            ),
          ],
        ),
        TextField(
          key: const Key('set-f-sos'),
          controller: _sos,
          enabled: e,
          maxLength: 30,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: s.t('set_f_sos')),
          onChanged: (_) => setState(() => _dirty = true),
        ),
        Text(s.t('set_f_roles'), style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 6,
          children: [
            for (final r in kAlertRoleChoices)
              FilterChip(
                key: Key('set-f-role-$r'),
                label: Text(s.t('role_$r')),
                selected: _roles.contains(r),
                onSelected: e
                    ? (v) => _change(() => v ? _roles.add(r) : _roles.remove(r))
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (e)
          FilledButton(
            key: const Key('set-save'),
            onPressed: _dirty && !_saving ? _save : null,
            child: Text(s.t('save')),
          ),
      ],
    );
  }
}

// ───────────────────────────── Commandes ─────────────────────────────

const kDelayStages = [
  'received',
  'confirmed',
  'preparing',
  'shipped',
  'refund_claim',
];

class _OrderSettings extends StatefulWidget {
  const _OrderSettings({required this.poll});
  final bool poll;
  @override
  State<_OrderSettings> createState() => _OrderSettingsState();
}

class _OrderSettingsState extends State<_OrderSettings>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? _delays;
  Map<String, dynamic>? _chat;
  Map<String, dynamic>? _proof;
  Object? _error;
  final _c = {
    for (final k in [...kDelayStages, 'chat', 'proof'])
      k: TextEditingController(),
  };
  bool _dirty = false;
  bool _saving = false;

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

  @override
  Future<void> reload() async {
    final api = AppScope.of(context).api;
    try {
      final d = jsonMap(await api.fn('orderDelaysGet'));
      Map<String, dynamic>? chat;
      Map<String, dynamic>? proof;
      try {
        chat = jsonMap(await api.fn('orderChatSettings', {}));
      } catch (_) {}
      try {
        proof = jsonMap(await api.fn('deliveryProofSettings', {}));
      } catch (_) {}
      if (!mounted || _dirty) return;
      setState(() {
        _delays = d;
        _chat = chat;
        _proof = proof;
        final v = jsonMap(d['delays']);
        for (final k in kDelayStages) {
          _c[k]!.text = v[k] == null ? '' : '${v[k]}';
        }
        _c['chat']!.text = chat?['retention_days'] == null
            ? ''
            : '${chat!['retention_days']}';
        _c['proof']!.text = proof?['retention_days'] == null
            ? ''
            : '${proof!['retention_days']}';
        _error = null;
      });
    } catch (e) {
      if (mounted && _delays == null) setState(() => _error = e);
    }
  }

  int? _int(String k) => int.tryParse(_c[k]!.text.trim());

  Future<void> _save() async {
    final s = S.of(context);
    final body = <String, dynamic>{
      for (final k in kDelayStages)
        if (_int(k) != null) k: _int(k),
    };
    for (final v in body.values) {
      if ((v as int) < 1 || v > 2160) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.t('set_o_rule'))));
        return;
      }
    }
    for (final k in ['chat', 'proof']) {
      final v = _int(k);
      if (_c[k]!.text.trim().isNotEmpty && (v == null || v < 1 || v > 3650)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.t('set_o_daysRule'))));
        return;
      }
    }
    setState(() => _saving = true);
    var ok = await saveWithIdentity(context, 'orderDelaysSave', body);
    if (ok && mounted && _chat?['can_edit'] == true) {
      ok = await _quiet('orderChatSettings', {'retention_days': _int('chat')});
    }
    if (ok && mounted && _proof?['can_edit'] == true) {
      ok = await _quiet('deliveryProofSettings', {
        'retention_days': _int('proof'),
      });
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) unawaited(reload());
  }

  /// Suite du même enregistrement (identité déjà confirmée).
  Future<bool> _quiet(String fn, Map<String, dynamic> body) async {
    try {
      await AppScope.of(context).api.fn(fn, body);
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
      return false;
    }
  }

  Widget _field(String k, String label, bool enabled, String unit) => TextField(
    key: Key('set-o-$k'),
    controller: _c[k],
    enabled: enabled,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label, suffixText: unit),
    onChanged: (_) => setState(() => _dirty = true),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final d = _delays;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final e = d['can_edit'] == true;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!e) readOnlyNote(context),
        Text(
          s.t('set_o_delays'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          s.t('set_o_delaysHint'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        for (final k in kDelayStages)
          _field(k, s.t('set_o_$k'), e, s.t('set_hours')),
        const SizedBox(height: 16),
        if (_chat?['ready'] == true)
          _field(
            'chat',
            s.t('set_o_chat'),
            _chat?['can_edit'] == true,
            s.t('set_days'),
          ),
        if (_proof?['ready'] == true)
          _field(
            'proof',
            s.t('set_o_proof'),
            _proof?['can_edit'] == true,
            s.t('set_days'),
          ),
        const SizedBox(height: 16),
        if (e)
          FilledButton(
            key: const Key('set-save'),
            onPressed: _dirty && !_saving ? _save : null,
            child: Text(s.t('save')),
          ),
      ],
    );
  }
}

// ───────────────────────────── Finances ─────────────────────────────

class _FinanceLink extends StatelessWidget {
  const _FinanceLink();
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(s.t('set_finances_d')),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => context.push('/equipe/finances'),
          icon: const Icon(Icons.account_balance),
          label: Text(s.t('fin_title')),
        ),
      ],
    );
  }
}

// ───────────────────────────── Modules ─────────────────────────────

const kModuleKeys = ['directs', 'ruchers', 'prets', 'api'];

class _ModuleSettings extends StatefulWidget {
  const _ModuleSettings({required this.poll});
  final bool poll;
  @override
  State<_ModuleSettings> createState() => _ModuleSettingsState();
}

class _ModuleSettingsState extends State<_ModuleSettings>
    with WidgetsBindingObserver, LiveReload {
  List<Map<String, dynamic>>? _mods;
  List<Map<String, dynamic>> _log = const [];
  Object? _error;
  String? _busy;

  @override
  bool get dirty => _busy != null;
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
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final api = AppScope.of(context).api;
    try {
      final m = jsonList(await api.fn('moduleStates'));
      var log = const <Map<String, dynamic>>[];
      try {
        log = jsonList(jsonMap(await api.fn('moduleSwitchBoard'))['log']);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _mods = m;
          _log = log;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && _mods == null) setState(() => _error = e);
    }
  }

  Future<void> _set(String key, bool on) async {
    setState(() => _busy = key);
    final ok = await saveWithIdentity(context, 'moduleSetEnabled', {
      'key': key,
      'enabled': on,
    });
    if (!mounted) return;
    setState(() => _busy = null);
    if (ok) unawaited(reload());
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final mods = _mods;
    if (mods == null) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          s.t('set_modules_hint'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        for (final m in mods)
          SwitchListTile(
            key: Key('set-mod-${m['key']}'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.has('mod_${m['key']}') ? s.t('mod_${m['key']}') : '${m['key']}',
            ),
            subtitle: s.has('mod_${m['key']}_d')
                ? Text(s.t('mod_${m['key']}_d'))
                : null,
            value: m['enabled'] == true,
            onChanged: _busy == null ? (v) => _set('${m['key']}', v) : null,
          ),
        if (_log.isNotEmpty) ...[
          const Divider(height: 28),
          Text(
            s.t('set_lastChanges'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final l in _log)
            Text(
              '${dateTime(context, DateTime.tryParse('${l['at'] ?? ''}'))} · '
              '${s.has('mod_${l['key']}') ? s.t('mod_${l['key']}') : l['key']} '
              '${l['enabled'] == true ? s.t('set_on') : s.t('set_off')} · ${l['by'] ?? '—'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ],
    );
  }
}

// ───────────────────────────── IA ─────────────────────────────

const kAiProviders = ['anthropic', 'cloudflare', 'gemini'];
const kAiTasks = [
  'bee_triage',
  'courier_doc',
  'courier_photo',
  'member_assistant',
];

class _AiSettings extends StatefulWidget {
  const _AiSettings({required this.poll});
  final bool poll;
  @override
  State<_AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends State<_AiSettings>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? _data;
  Object? _error;
  Map<String, bool> _providers = {};
  Map<String, List<String>> _chains = {};
  final Map<String, TextEditingController> _models = {};
  bool _dirty = false;
  bool _saving = false;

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
    for (final c in _models.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _model(String t, String p) =>
      _models.putIfAbsent('$t/$p', TextEditingController.new);

  @override
  Future<void> reload() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('aiSettingsGet'));
      if (!mounted || _dirty) return;
      final prov = jsonMap(d['providers']);
      final tasks = jsonMap(d['tasks']);
      setState(() {
        _data = d;
        _providers = {for (final p in kAiProviders) p: prov[p] == true};
        _chains = {};
        for (final t in kAiTasks) {
          final v = jsonMap(tasks[t]);
          final chain = [
            for (final p in (v['chain'] as List? ?? const [])) '$p',
          ];
          _chains[t] = chain.isNotEmpty
              ? chain
              : [
                  for (final p in const ['gemini', 'anthropic', 'cloudflare'])
                    if (_providers[p] == true) p,
                ];
          final models = jsonMap(v['models']);
          for (final p in kAiProviders) {
            _model(t, p).text = '${models[p] ?? ''}';
          }
        }
        _error = null;
      });
    } catch (e) {
      if (mounted && _data == null) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final tasks = <String, dynamic>{};
    for (final t in kAiTasks) {
      final chain = _chains[t] ?? const [];
      if (chain.isEmpty) continue;
      final models = <String, String>{
        for (final p in chain)
          if (_model(t, p).text.trim().isNotEmpty) p: _model(t, p).text.trim(),
      };
      tasks[t] = {'chain': chain, if (models.isNotEmpty) 'models': models};
    }
    setState(() => _saving = true);
    final ok = await saveWithIdentity(context, 'aiSettingsSave', {
      'providers': _providers,
      'tasks': tasks,
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) unawaited(reload());
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    final configured = jsonMap(d['configured']);
    final defaults = jsonMap(d['defaults']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(s.t('set_ai_hint'), style: Theme.of(context).textTheme.bodySmall),
        for (final p in kAiProviders)
          SwitchListTile(
            key: Key('set-ai-$p'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('ai_$p')),
            subtitle: Text(
              configured[p] == true
                  ? s.t('set_ai_keyOk')
                  : s.t('set_ai_keyMissing'),
            ),
            value: _providers[p] == true,
            onChanged: (v) => setState(() {
              _providers[p] = v;
              _dirty = true;
            }),
          ),
        const Divider(height: 24),
        for (final t in kAiTasks) ...[
          Text(s.t('ai_t_$t'), style: Theme.of(context).textTheme.titleSmall),
          for (var i = 0; i < 3; i++)
            if (i <= (_chains[t]?.length ?? 0))
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      key: Key('set-ai-$t-$i'),
                      initialValue: i < (_chains[t]?.length ?? 0)
                          ? _chains[t]![i]
                          : null,
                      decoration: InputDecoration(
                        labelText: s.t('set_ai_rank', {'n': '${i + 1}'}),
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(s.t('set_ai_none')),
                        ),
                        for (final p in kAiProviders)
                          if (!(_chains[t] ?? const []).contains(p) ||
                              (i < (_chains[t]?.length ?? 0) &&
                                  _chains[t]![i] == p))
                            DropdownMenuItem<String?>(
                              value: p,
                              child: Text(
                                '${s.t('ai_$p')}${_providers[p] == true ? '' : ' (${s.t('set_off')})'}',
                              ),
                            ),
                      ],
                      onChanged: (p) => setState(() {
                        final chain = [...?_chains[t]];
                        if (i < chain.length) {
                          if (p == null) {
                            chain.removeRange(i, chain.length);
                          } else {
                            chain[i] = p;
                          }
                        } else if (p != null) {
                          chain.add(p);
                        }
                        _chains[t] = chain;
                        _dirty = true;
                      }),
                    ),
                  ),
                  if (i < (_chains[t]?.length ?? 0)) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _model(t, _chains[t]![i]),
                        decoration: InputDecoration(
                          labelText: s.t('set_ai_model'),
                          hintText:
                              '${jsonMap(defaults[t])[_chains[t]![i]] ?? ''}',
                        ),
                        onChanged: (_) => setState(() => _dirty = true),
                      ),
                    ),
                  ],
                ],
              ),
          const SizedBox(height: 12),
        ],
        FilledButton(
          key: const Key('set-save'),
          onPressed: _dirty && !_saving ? _save : null,
          child: Text(s.t('save')),
        ),
      ],
    );
  }
}

// ───────────────────────────── Services raccordés ─────────────────────────────

class _ServiceHealth extends StatefulWidget {
  const _ServiceHealth({required this.poll});
  final bool poll;
  @override
  State<_ServiceHealth> createState() => _ServiceHealthState();
}

class _ServiceHealthState extends State<_ServiceHealth>
    with WidgetsBindingObserver, LiveReload {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  bool get dirty => false;
  @override
  bool get pollEnabled => false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => startLive());
  }

  @override
  void dispose() {
    stopLive();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('platformHealth'));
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

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(
            s.t('set_checkedAt', {
              'at': dateTime(
                context,
                DateTime.tryParse('${d['checked_at'] ?? ''}'),
              ),
            }),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          for (final x in jsonList(d['services']))
            ListTile(
              key: Key('set-svc-${x['key']}'),
              leading: Icon(
                x['present'] != true
                    ? Icons.cancel
                    : x['valid'] == false
                    ? Icons.error
                    : Icons.check_circle,
                color: x['present'] != true || x['valid'] == false
                    ? const Color(0xFFC62828)
                    : const Color(0xFF2E7D32),
              ),
              title: Text('${x['label'] ?? x['key']}'),
              subtitle: Text(
                x['present'] != true
                    ? s.t('set_svc_missing', {'what': '${x['blocks'] ?? ''}'})
                    : x['valid'] == false
                    ? s.t('set_svc_refused')
                    : s.t('set_svc_ok'),
              ),
            ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Historique ─────────────────────────────

class _History extends StatefulWidget {
  const _History({required this.poll});
  final bool poll;
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History>
    with WidgetsBindingObserver, LiveReload {
  List<Map<String, dynamic>>? _rows;
  Object? _error;

  @override
  bool get dirty => false;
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
    super.dispose();
  }

  @override
  Future<void> reload() async {
    try {
      final r = jsonList(
        await AppScope.of(context).api.fn('settingsHistory', {}),
      );
      if (mounted) {
        setState(() {
          _rows = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && _rows == null) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_error != null) {
      return Center(child: ErrorState(_error!, onRetry: reload));
    }
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (rows.isEmpty)
            EmptyState(s.t('set_noHistory'), icon: Icons.history),
          for (final r in rows)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['target'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${dateTime(context, DateTime.tryParse('${r['at'] ?? ''}'))} · ${r['by'] ?? '—'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    for (final c in jsonList(r['changes']))
                      Text(
                        '${c['field'] ?? c['key'] ?? ''} : ${c['before'] ?? '—'} → ${c['after'] ?? '—'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
