// Nombre de notifications non lues (propriétaire, 09/12/2026 : « le nombre de notifications »).
// Lu sur le serveur (myNotifications) à l'ouverture, au retour dans l'application, toutes les
// minutes, à chaque notification reçue application ouverte et après chaque lecture.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api.dart';
import 'auth.dart';
import 'live_sync.dart';

class NotificationCount extends ChangeNotifier with WidgetsBindingObserver {
  NotificationCount._();
  static final instance = NotificationCount._();

  Api? _api;
  AuthService? _auth;
  Timer? _timer;
  int _unread = 0;
  bool _busy = false;

  int get unread => _unread;

  void attach(Api api, AuthService auth) {
    if (_api != null) return;
    _api = api;
    _auth = auth;
    auth.addListener(_onAuth);
    WidgetsBinding.instance.addObserver(this);
    // Relecture de secours : seulement au premier plan, et espacée quand le temps réel est actif.
    var tick = 0;
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      tick++;
      if (!appInForeground() || (LiveSync.instance.connected && tick % 5 != 0)) return;
      refresh();
    });
    // Lue, supprimée ou reçue sur un autre appareil : compteur à jour tout de suite.
    LiveSync.instance.signals.listen((scope) {
      if (scope == 'notifications' || scope == 'reconnected') unawaited(refresh());
    });
    unawaited(refresh());
  }

  void _onAuth() {
    if (_auth?.signedIn != true) {
      set(0);
    } else {
      unawaited(refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  void set(int n) {
    if (n == _unread) return;
    _unread = n < 0 ? 0 : n;
    notifyListeners();
  }

  Future<void> refresh() async {
    final api = _api;
    if (api == null || _auth?.signedIn != true || _busy) return;
    _busy = true;
    try {
      final r = await api.fn('myNotifications');
      if (r is Map && r['unread'] is num) set((r['unread'] as num).toInt());
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
