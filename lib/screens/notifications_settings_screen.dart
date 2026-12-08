// Réglages des notifications dans l'application (propriétaire, 08/12/2026 : « je n'ai pas vu
// l'option qui permet d'activer les notifications »). Autorisation du téléphone, inscription de
// ce téléphone, son, familles reçues (mêmes réglages que la page Notifications du site :
// notificationPrefs / saveNotificationPrefs), et notification d'essai réelle (pushNativeTest).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/push.dart';
import '../strings.dart';
import '../ui/common.dart';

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
    return Scaffold(
      appBar: AppBar(title: Text(s.t('notifSettings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!pushSupported && widget.permission == null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(s.t('notifUnsupported')),
              ),
            )
          else ...[
            Card(
              child: ListTile(
                key: const Key('notif-permission'),
                leading: Icon(
                  granted ? Icons.notifications_active : Icons.notifications_off,
                ),
                title: Text(s.t('notifPhone')),
                subtitle: Text(
                  _perm == null
                      ? '…'
                      : granted
                      ? s.t('notifAllowed')
                      : s.t('notifBlocked'),
                ),
                trailing: granted
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : FilledButton(
                        key: const Key('notif-allow'),
                        onPressed: _askPermission,
                        child: Text(s.t('allow')),
                      ),
                onTap: granted ? null : _askPermission,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: Text(
                registered ? s.t('notifRegistered') : s.t('notifNotRegistered'),
                key: const Key('notif-registered'),
                style: t.bodySmall,
              ),
            ),
            if (_batteryFree == false)
              Card(
                child: ListTile(
                  key: const Key('notif-battery'),
                  leading: const Icon(Icons.battery_alert, color: Colors.orange),
                  title: Text(s.t('notifBattery')),
                  subtitle: Text(s.t('notifBatteryHelp')),
                  onTap: () async {
                    await Permission.ignoreBatteryOptimizations.request();
                    await _refreshPermission();
                  },
                ),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('notif-test'),
              onPressed: _testing ? null : _test,
              icon: const Icon(Icons.send),
              label: Text(s.t('notifTest')),
            ),
          ],
          const SizedBox(height: 20),
          if (_error != null)
            ErrorState(_error!, onRetry: _loadPrefs)
          else ...[
            SwitchListTile(
              key: const Key('notif-sound'),
              contentPadding: EdgeInsets.zero,
              value: _sound,
              title: Text(s.t('notifSound')),
              onChanged: _saving ? null : (v) => _save(sound: v),
            ),
            const SizedBox(height: 8),
            Text(s.t('notifFamilies'), style: t.titleMedium),
            for (final f in kNotifFamilies)
              SwitchListTile(
                key: Key('notif-family-$f'),
                contentPadding: EdgeInsets.zero,
                value: kLockedFamilies.contains(f) || !_muted.contains(f),
                title: Text(s.t('cat_$f')),
                subtitle: kLockedFamilies.contains(f)
                    ? Text(s.t('notifLocked'))
                    : null,
                onChanged: kLockedFamilies.contains(f) || _saving
                    ? null
                    : (on) => _save(
                        muted: on ? (_muted.toSet()..remove(f)) : (_muted.toSet()..add(f)),
                      ),
              ),
          ],
        ],
      ),
    );
  }
}
