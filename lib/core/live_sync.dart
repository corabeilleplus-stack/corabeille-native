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

import 'package:flutter/widgets.dart' show State, StatefulWidget;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sujets émis : notifications, profile, roles, account, tasks, display, orders, reconnected.
class LiveSync {
  LiveSync._();
  static final instance = LiveSync._();

  final _signals = StreamController<String>.broadcast();
  Stream<String> get signals => _signals.stream;

  RealtimeChannel? _channel;
  String? _user;

  /// Émet un signal (notification reçue au premier plan, essais).
  void emit(String scope) {
    if (!_signals.isClosed) _signals.add(scope);
  }

  /// Suit le compte connecté : s'abonne à ses signaux, se désabonne à la déconnexion.
  void attach(SupabaseClient client) {
    final user = client.auth.currentUser?.id;
    if (user == _user) return;
    final old = _channel;
    _channel = null;
    _user = user;
    if (old != null) unawaited(client.removeChannel(old));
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
          // Reconnexion (réseau revenu, application rouverte) : tout est relu une fois.
          if (status == RealtimeSubscribeStatus.subscribed) emit('reconnected');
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
