// Synchronisation instantanée entre les appareils d'un compte (propriétaire, 09–10/12/2026 :
// « tout synchronisé en temps réel, entre appareils et les comptes sur le site, l'application
// web »). L'application écoute en temps réel (Supabase Realtime) :
// - account_sync (0172) : un signal sans donnée par sujet (notifications, profile, roles,
//   account, tasks), une ligne par compte, lisible seulement par son propriétaire ;
// - account_states : réglages d'affichage et préférences du compte (déjà publiés, lus seulement
//   par leur propriétaire) ;
// - orders : commandes visibles par ce compte (ses achats ; boutique et administration).
// Un signal ne transporte rien : l'écran relit ses données par les fonctions du serveur, qui
// gardent tous leurs contrôles. Sans réseau ou avant la migration, rien n'arrive et les écrans
// gardent leur relecture régulière (LiveReload).
import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, State, StatefulWidget, WidgetsBinding;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sujets émis : notifications, profile, roles, account, tasks, display, orders, reconnected.
class LiveSync {
  LiveSync._();
  static final instance = LiveSync._();

  final _signals = StreamController<String>.broadcast();
  Stream<String> get signals => _signals.stream;

  RealtimeChannel? _channel;
  String? _user;

  /// Abonnement temps réel actif (les relectures régulières peuvent alors s'espacer).
  bool connected = false;

  // Protection des ressources de l'appareil (incident 0.56 : boucle de signaux) :
  // - au plus un signal par sujet toutes les 1,5 s (les suivants sont regroupés) ;
  // - plus de 15 signaux d'un même sujet en une minute : ce sujet est ignoré 2 minutes.
  final _last = <String, DateTime>{};
  final _pending = <String, Timer>{};
  final _window = <String, List<DateTime>>{};
  final _mutedUntil = <String, DateTime>{};

  /// Émet un signal (notification reçue au premier plan, essais).
  void emit(String scope) {
    if (_signals.isClosed) return;
    final now = DateTime.now();
    final muted = _mutedUntil[scope];
    if (muted != null && now.isBefore(muted)) return;
    final w = (_window[scope] ??= [])..removeWhere((t) => now.difference(t).inSeconds >= 60);
    w.add(now);
    if (w.length > 15) {
      _mutedUntil[scope] = now.add(const Duration(minutes: 2));
      w.clear();
      return;
    }
    final last = _last[scope];
    if (last != null && now.difference(last) < const Duration(milliseconds: 1500)) {
      _pending[scope] ??= Timer(const Duration(milliseconds: 1500) - now.difference(last), () {
        _pending.remove(scope);
        _last[scope] = DateTime.now();
        if (!_signals.isClosed) _signals.add(scope);
      });
      return;
    }
    _last[scope] = now;
    _signals.add(scope);
  }

  /// Essais : remet les compteurs à zéro.
  void resetForTest() {
    for (final t in _pending.values) {
      t.cancel();
    }
    _pending.clear();
    _last.clear();
    _window.clear();
    _mutedUntil.clear();
  }

  /// Suit le compte connecté : s'abonne à ses signaux, se désabonne à la déconnexion.
  void attach(SupabaseClient client) {
    final user = client.auth.currentUser?.id;
    if (user == _user) return;
    final old = _channel;
    _channel = null;
    _user = user;
    if (old != null) unawaited(client.removeChannel(old));
    connected = false;
    if (user == null) return;
    PostgresChangeFilter mine(String column) =>
        PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: column, value: user);
    _channel = client
        .channel('sync-$user')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'account_sync',
          filter: mine('user_id'),
          callback: (p) {
            final scope = p.newRecord['scope'] ?? p.oldRecord['scope'];
            if (scope is String && scope.isNotEmpty) emit(scope);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'account_states',
          filter: mine('owner_id'),
          callback: (_) => emit('display'),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          callback: (_) => emit('orders'),
        )
        .subscribe((status, _) {
          connected = status == RealtimeSubscribeStatus.subscribed;
          // Reconnexion (réseau revenu, application rouverte) : tout est relu une fois.
          if (connected) emit('reconnected');
        });
  }
}

/// Pour un écran : relit ses données dès qu'un sujet change ailleurs (600 ms de regroupement).
/// [scopes] nul : tous les sujets. Arrêté automatiquement à la fermeture de l'écran.
mixin SyncRefresh<T extends StatefulWidget> on State<T> {
  StreamSubscription<String>? _syncSub;
  Timer? _syncTimer;

  void listenSync(void Function() onChange, {Set<String>? scopes}) {
    unawaited(_syncSub?.cancel());
    _syncSub = LiveSync.instance.signals.listen((scope) {
      if (scopes != null && scope != 'reconnected' && !scopes.contains(scope)) return;
      _syncTimer?.cancel();
      _syncTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) onChange();
      });
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    unawaited(_syncSub?.cancel());
    super.dispose();
  }
}

/// Application au premier plan (les relectures régulières s'arrêtent en arrière-plan :
/// batterie et données mobiles ; elles reprennent au retour).
bool appInForeground() {
  final st = WidgetsBinding.instance.lifecycleState;
  return st == null || st == AppLifecycleState.resumed;
}

/// Faut-il envoyer les réglages d'affichage de l'appareil vers le compte ?
/// Jamais en réponse à un signal (sinon : écriture → signal → écriture… la boucle de la 0.56),
/// jamais quand le compte vient d'être appliqué, et seulement si l'appareil est strictement plus récent.
bool displayPushNeeded({
  required bool fromSignal,
  required bool merged,
  required DateTime? local,
  required Object? account,
}) {
  if (fromSignal || merged || local == null) return false;
  final remote = account is Map ? DateTime.tryParse('${account['updated_at'] ?? ''}') : null;
  return remote == null || local.isAfter(remote);
}
