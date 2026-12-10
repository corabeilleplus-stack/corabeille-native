// Réglages des notifications dans l'application (propriétaire, 08/12/2026 : « je n'ai pas vu
// l'option qui permet d'activer les notifications »). Autorisation du téléphone, inscription de
// ce téléphone, son, familles reçues (mêmes réglages que la page Notifications du site :
// notificationPrefs / saveNotificationPrefs), et notification d'essai réelle (pushNativeTest).
// Organisation (10/12/2026) : une carte « Ce téléphone », puis « Quoi recevoir ? » en petites
// cartes de familles avec des cases à cocher (2 à 3 fois plus dense que des interrupteurs).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/push.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

/// Familles d'alertes (mêmes identifiants que src/lib/notification-categories.js du site).
const kNotifFamilies = [
  'commandes',
  'livraisons',
  'paiements',
  'prets',
  'terrain',
  'formations',
  'messages',
  'diffusion',
  'app',
  'annonces',
  'compte',
  'autres',
];
const kLockedFamilies = {'compte'};

class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key, this.permission});

  /// Autorisation du téléphone (remplacée dans les essais).
  final Future<PermissionStatus> Function({bool ask})? permission;

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> with WidgetsBindingObserver {
  PermissionStatus? _perm;
  bool? _batteryFree;
  bool _sound = true;
  Set<String> _muted = {};
  bool _loaded = false;
  bool _saving = false;
  bool _testing = false;
  Object? _error;

  Future<PermissionStatus> _status({bool ask = false}) async {
    if (widget.permission != null) return widget.permission!(ask: ask);
    if (!pushSupported) return PermissionStatus.denied;
    return ask
        ? Permission.notification.request()
        : Permission.notification.status;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Retour des réglages du téléphone : on relit l'autorisation.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) unawaited(_refreshPermission());
  }

  Future<void> _refreshPermission() async {
    final p = await _status();
    if (mounted) setState(() => _perm = p);
    if (pushSupported && widget.permission == null) {
      try {
        final b = await Permission.ignoreBatteryOptimizations.isGranted;
        if (mounted) setState(() => _batteryFree = b);
      } catch (_) {}
    }
    if (p.isGranted) await PushService.current?.registerNow();
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      unawaited(_refreshPermission());
      unawaited(_loadPrefs());
    }
  }

  Future<void> _loadPrefs() async {
    try {
      final d = await AppScope.of(context).api.fn('notificationPrefs');
      final m = d is Map ? d : const {};
      if (!mounted) return;
      setState(() {
        _sound = m['sound'] != false;
        _muted = {for (final x in (m['muted'] as List? ?? const [])) '$x'};
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save({bool? sound, Set<String>? muted}) async {
    final before = (_sound, _muted);
    setState(() {
      _saving = true;
      if (sound != null) _sound = sound;
      if (muted != null) _muted = muted;
    });
    try {
      await AppScope.of(context).api.fn('saveNotificationPrefs', {
        'sound': ?sound,
        if (muted != null) 'muted': muted.toList()..sort(),
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _sound = before.$1;
          _muted = before.$2;
        });
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(errorText(context, e))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _askPermission() async {
    var p = await _status(ask: true);
    if (!p.isGranted && (p.isPermanentlyDenied || p.isDenied)) {
      await openAppSettings();
      p = await _status();
    }
    if (mounted) setState(() => _perm = p);
    if (p.isGranted) await PushService.current?.registerNow();
    if (mounted) setState(() {});
  }

  Future<void> _test() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _testing = true);
    try {
      final d = await AppScope.of(context).api.fn('pushNativeTest');
      final m = d is Map ? d : const {};
      final msg = m['ready'] == false
          ? s.t('notifTestNotReady')
          : (m['devices'] ?? 0) == 0
          ? s.t('notifTestNone')
          : s.t('notifTestSent', {'n': '${m['sent'] ?? 0}'});
      messenger?.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (mounted) {
        messenger?.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final granted = _perm?.isGranted == true;
    final registered = PushService.current?.registered != null;

    // 1. Ce téléphone : autorisation, inscription, batterie, essai (une seule carte).
    final phone = (!pushSupported && widget.permission == null)
        ? ListGroup(
            title: s.t('ns_phone'),
            children: [CompactTile(icon: Icons.info_outline, title: s.t('notifUnsupported'))],
          )
        : ListGroup(
            title: s.t('ns_phone'),
            footer: registered ? s.t('notifRegistered') : s.t('notifNotRegistered'),
            children: [
              CompactTile(
                key: const Key('notif-permission'),
                icon: granted ? Icons.notifications_active : Icons.notifications_off,
                title: s.t('notifPhone'),
                subtitle: _perm == null ? '…' : granted ? s.t('notifAllowed') : s.t('notifBlocked'),
                trailing: granted
                    ? const Icon(Icons.check_circle, color: Brand.forest)
                    : FilledButton(
                        key: const Key('notif-allow'),
                        onPressed: _askPermission,
                        child: Text(s.t('allow')),
                      ),
                onTap: granted ? null : _askPermission,
              ),
              if (_batteryFree == false)
                CompactTile(
                  key: const Key('notif-battery'),
                  icon: Icons.battery_alert,
                  title: s.t('notifBattery'),
                  subtitle: s.t('notifBatteryHelp'),
                  onTap: () async {
                    await Permission.ignoreBatteryOptimizations.request();
                    await _refreshPermission();
                  },
                ),
              SwitchListTile(
                key: const Key('notif-sound'),
                dense: true,
                visualDensity: VisualDensity.compact,
                secondary: Icon(Icons.volume_up_outlined, color: goldText(context)),
                value: _sound,
                title: Text(s.t('notifSound')),
                onChanged: _saving || _error != null ? null : (v) => _save(sound: v),
              ),
              CompactTile(
                key: const Key('notif-test'),
                icon: Icons.send_outlined,
                title: s.t('notifTest'),
                trailing: _testing
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.chevron_right, size: 20),
                onTap: _testing ? null : _test,
              ),
            ],
          );

    // 2. Quoi recevoir : familles regroupées, cases à cocher compactes.
    Widget family(String f) {
      final locked = kLockedFamilies.contains(f);
      return CheckboxListTile(
        key: Key('notif-family-$f'),
        dense: true,
        visualDensity: VisualDensity.compact,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        value: locked || !_muted.contains(f),
        title: Text(s.t('cat_$f')),
        subtitle: locked ? Text(s.t('notifLocked')) : null,
        onChanged: locked || _saving
            ? null
            : (on) => _save(muted: on == true ? (_muted.toSet()..remove(f)) : (_muted.toSet()..add(f))),
      );
    }

    Widget group(String title, IconData icon, List<String> fams) => Card(
      key: Key('notif-group-${fams.first}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 2),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: goldText(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(title, style: t.titleSmall, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            for (final f in fams) family(f),
          ],
        ),
      ),
    );

    final groups = [
      group(s.t('grp_commerce'), Icons.storefront_outlined, ['commandes', 'livraisons', 'paiements']),
      group(s.t('ns_field'), Icons.agriculture, ['terrain', 'prets']),
      group(s.t('ns_learning'), Icons.school_outlined, ['formations', 'diffusion']),
      group(s.t('ns_talk'), Icons.forum_outlined, ['messages', 'annonces']),
      group(s.t('ns_appAccount'), Icons.verified_user_outlined, ['compte', 'app', 'autres']),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(s.t('notifSettings'))),
      body: LayoutBuilder(
        builder: (context, c) {
          final cols = c.maxWidth >= 1000 ? 3 : c.maxWidth >= 600 ? 2 : 1;
          final prefs = _error != null
              ? ErrorState(_error!, onRetry: _loadPrefs)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                      child: Text(s.t('ns_what'), style: t.labelLarge?.copyWith(color: goldText(context))),
                    ),
                    if (cols == 1)
                      for (final g in groups) Padding(padding: const EdgeInsets.only(bottom: 10), child: g)
                    else
                      SimpleGrid(columns: cols, equalHeight: false, children: groups),
                  ],
                );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (c.maxWidth >= 1000)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 360, child: phone),
                    const SizedBox(width: 20),
                    Expanded(
                      child: _error != null
                          ? prefs
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                                  child: Text(s.t('ns_what'), style: t.labelLarge?.copyWith(color: goldText(context))),
                                ),
                                SimpleGrid(columns: 2, equalHeight: false, children: groups),
                              ],
                            ),
                    ),
                  ],
                )
              else ...[phone, prefs],
            ],
          );
        },
      ),
    );
  }
}
