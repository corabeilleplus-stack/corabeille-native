// Notifications de l'application (propriétaire, 08/12/2026 : modules firebase_core,
// firebase_messaging, flutter_local_notifications ; projet Firebase « CORABEILLE » sans Google
// Analytics). Les mêmes alertes que sur le site (commandes, livraisons, urgences, annonces…)
// arrivent sur le téléphone, avec l'abeille dans la barre des notifications. Le serveur respecte
// les familles coupées et le son choisis dans Notifications (comme sur le site).
// Android seulement pour l'instant : iPhone et Mac attendent le compte Apple Developer ; sur
// Windows et Linux, Firebase n'envoie pas de notifications.
// Sans configuration Firebase (compilation d'essai), rien ne se passe et rien ne casse.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../api.dart';
import 'auth.dart';
import 'notif_count.dart';
import 'calls.dart';
import 'updates.dart';
import 'live_sync.dart';

/// Canaux Android (mêmes noms que le serveur, src/lib/fcm.server.ts). v2 (08/12/2026) : un canal
/// déjà créé garde son importance pour toujours ; les anciens (importance normale, sans
/// bandeau) sont supprimés et remplacés par ceux-ci (bandeau, son, vibration, écran allumé).
const kChannelNormal = 'corabeille_alertes_v2';
const kChannelUrgent = 'corabeille_urgent_v2';
const kChannelQuiet = 'corabeille_discret_v2';
const kOldChannels = ['corabeille', 'corabeille_urgent', 'corabeille_discret'];

/// Page de l'application pour une adresse du site reçue avec l'alerte (jamais une page web).
String routeForServerUrl(String? url) {
  if (url == null || url.isEmpty) return '/fil';
  var path = url;
  final full = Uri.tryParse(url);
  if (full != null && full.hasScheme) {
    if (full.host != 'corabeille.com' && full.host != 'www.corabeille.com') {
      return '/fil';
    }
    path = full.path;
  }
  path = path.split('?').first.split('#').first;
  if (path == '/maj') return '/maj';
  final call = RegExp(r'^/appel/([0-9a-f-]{36})$').firstMatch(path);
  if (call != null) return '/appel/${call.group(1)}';
  if (path.startsWith('/notifications')) return '/notifications';
  if (path.startsWith('/membre/profil') ||
      path.startsWith('/admin/mon-profil') ||
      path.startsWith('/parametres/compte')) {
    return '/compte';
  }
  if (path.startsWith('/admin/commandes')) {
    final q =
        full?.queryParameters['q'] ?? Uri.tryParse(url)?.queryParameters['q'];
    return q == null || q.isEmpty
        ? '/equipe/commandes'
        : Uri(path: '/equipe/commandes', queryParameters: {'q': q}).toString();
  }
  // Pages d'administration qui ont leur écran natif (notifications ouvertes dans l'application).
  final q = full?.queryParameters ?? Uri.tryParse(url)?.queryParameters ?? const {};
  const native = {
    '/admin/preparation': '/equipe/preparation',
    '/admin/logiciels': '/equipe/logiciels',
    '/admin/production': '/equipe/production',
    '/admin/services': '/equipe/services',
    '/admin/opportunites': '/equipe/opportunites',
    '/admin/mes-directs': '/equipe/mes-directs',
    '/admin/boites': '/equipe/boites',
    '/membre/formations': '/mes-formations',
    '/admin/boutique': '/equipe/stock',
    '/admin/stock': '/equipe/stock',
    '/admin/diagnostics': '/equipe/diagnostics',
    '/admin/blog': '/equipe/articles',
    '/admin/crm': '/equipe/clients',
    '/admin/formations': '/equipe/formations',
    '/admin/finances': '/equipe/finances',
    '/admin/terrain': '/equipe/terrain',
    '/admin/ruchers': '/equipe/ruchers',
    '/membre/ruchers': '/mes-ruchers',
    '/admin/directs': '/equipe/studio',
    '/admin/entrees': '/equipe/entrees',
    '/admin/mes-taches': '/equipe/taches',
    '/admin/apiculteurs': '/equipe/apiculteurs',
    '/admin/prets': '/equipe/prets',
    '/membre/prets': '/mes-prets',
    '/admin/statistiques': '/equipe/statistiques',
    '/admin/partenaires': '/equipe/partenaires',
    '/admin/formulaires': '/equipe/formulaires',
  };
  for (final e in native.entries) {
    if (path == e.key || path.startsWith('${e.key}/')) return e.value;
  }
  if (path.startsWith('/admin/reglages')) {
    if (q['s'] == 'comptes') {
      return q['onglet'] == 'taches' ? '/equipe/comptes?onglet=taches' : '/equipe/comptes';
    }
    // Alerte de la surveillance de sécurité (0233) : ouvre l'onglet Surveillance.
    if (q['s'] == 'securite') return '/equipe/comptes?onglet=surveillance';
    return '/equipe/reglages';
  }
  if (path.startsWith('/admin')) return '/equipe';
  if (path.startsWith('/terrain')) return '/terrain';
  if (path.startsWith('/producteur')) return '/producteur';
  if (path.startsWith('/livreur')) return '/livreur';
  if (path.startsWith('/urgence') || path.contains('abeilles')) {
    return '/urgence';
  }
  if (path.contains('commande')) return '/commandes';
  if (path.startsWith('/panier')) return '/panier';
  if (path.startsWith('/boutique') || path.startsWith('/produit')) {
    return '/boutique';
  }
  if (path.startsWith('/direct')) return '/directs';
  if (path.startsWith('/membre') ||
      path.startsWith('/parametres') ||
      path.startsWith('/notifications')) {
    return '/moi';
  }
  return '/fil';
}

/// Contenu caché d'une notification affichée par l'application : lien et identifiant de la
/// notification enregistrée (pour la marquer lue quand on la touche). Les anciennes
/// notifications ne portaient que le lien : elles restent comprises.
String notificationPayload(String? url, String? nid) =>
    nid == null || nid.isEmpty
    ? (url ?? '')
    : jsonEncode({'url': url ?? '', 'nid': nid});

({String? url, String? nid}) readNotificationPayload(String? p) {
  if (p != null && p.startsWith('{')) {
    try {
      final m = jsonDecode(p);
      if (m is Map) {
        final nid = '${m['nid'] ?? ''}';
        return (url: '${m['url'] ?? ''}', nid: _isUuid(nid) ? nid : null);
      }
    } catch (_) {}
  }
  return (url: p, nid: null);
}

bool _isUuid(String v) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(v);

/// Bouton « Mettre à jour » des notifications de nouvelle version.
const kUpdateAction = 'maj';

/// Notification « Nouvelle version » avec le bouton « Mettre à jour » (message « données
/// seules » du serveur, src/lib/native-release-announce.server.ts). Utilisable application
/// fermée (moteur d'arrière-plan) comme ouverte.
Future<void> showUpdateNotification(
  Map<String, dynamic> data, {
  FlutterLocalNotificationsPlugin? plugin,
}) async {
  final local = plugin ?? FlutterLocalNotificationsPlugin();
  if (plugin == null) {
    await local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_bee'),
      ),
    );
  }
  final fr =
      WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';
  await local
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(
        AndroidNotificationChannel(
          kChannelNormal,
          fr ? 'Alertes CORABEILLE' : 'CORABEILLE alerts',
          importance: Importance.high,
          enableVibration: true,
        ),
      );
  final version = '${data['version'] ?? ''}';
  await local.show(
    id: 9000 + (version.hashCode & 0xfff),
    title:
        '${data['title'] ?? (fr ? 'Nouvelle version de CORABEILLE' : 'New CORABEILLE version')}',
    body: '${data['body'] ?? version}',
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        kChannelNormal,
        fr ? 'Alertes CORABEILLE' : 'CORABEILLE alerts',
        icon: 'ic_stat_bee',
        color: const Color(0xFFC49A4A),
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
        actions: [
          AndroidNotificationAction(
            kUpdateAction,
            fr ? 'Mettre à jour' : 'Update',
            showsUserInterface: true,
            cancelNotification: true,
          ),
        ],
      ),
    ),
    payload: '/maj',
  );
}

/// Messages reçus application fermée ou en arrière-plan (moteur séparé).
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage m) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (m.data['kind'] == 'incoming_call') {
    await showIncomingCall(m.data);
  } else if (m.data['kind'] == 'call_cancel') {
    await cancelIncomingCall(m.data);
  } else if (m.data['kind'] == 'app_update') {
    await showUpdateNotification(m.data);
  }
}

/// Pont vers Firebase, remplaçable dans les essais.
abstract class PushTransport {
  Future<bool> init();
  Future<void> requestPermission();

  /// Jeton d'envoi de ce téléphone (jeton FCM, celui que le serveur utilise), ou null.
  Future<String?> token();

  /// Nouveau jeton quand Firebase le renouvelle.
  Stream<String> get tokenRefresh;

  /// Détruit le jeton chez Firebase (déconnexion).
  Future<void> deleteToken();

  /// Alertes reçues pendant que l'application est ouverte (titre, texte, données).
  Stream<RemoteMessage> get foreground;

  /// Alerte touchée : application en arrière-plan, ou fermée (message de départ).
  Stream<RemoteMessage> get opened;
  Future<RemoteMessage?> initial();
}

class FirebasePushTransport implements PushTransport {
  @override
  Future<bool> init() async {
    try {
      await Firebase.initializeApp();
      return true;
    } catch (e) {
      // Pas de google-services.json (compilation d'essai) : pas de notifications.
      debugPrint('[notifications] Firebase indisponible : $e');
      return false;
    }
  }

  FirebaseMessaging get _m => FirebaseMessaging.instance;
  @override
  Future<void> requestPermission() async {
    await _m.requestPermission();
  }

  // getToken / onTokenRefresh / deleteToken : marqués « dépréciés » par firebase_messaging 17
  // au profit de register() / onRegistered, qui rendent un identifiant d'INSTALLATION (FID) et
  // non le jeton d'envoi : l'API HTTP v1 du serveur a besoin du jeton FCM (corrigé le 08/12/2026,
  // aucun téléphone ne s'inscrivait).
  @override
  // ignore: deprecated_member_use
  Future<String?> token() => _m.getToken();
  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => _m.onTokenRefresh;
  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _m.deleteToken();
  @override
  Stream<RemoteMessage> get foreground => FirebaseMessaging.onMessage;
  @override
  Stream<RemoteMessage> get opened => FirebaseMessaging.onMessageOpenedApp;
  @override
  Future<RemoteMessage?> initial() => _m.getInitialMessage();
}

bool get pushSupported {
  if (kIsWeb) return false;
  try {
    return Platform.isAndroid;
  } catch (_) {
    return false;
  }
}

class PushService {
  PushService({
    required this.api,
    required this.auth,
    required this.open,
    PushTransport? transport,
    this.platform = 'android',
    this.appVersion = kAppVersion,
    this.showLocal = true,
  }) : transport = transport ?? FirebasePushTransport();

  final Api api;
  final AuthService auth;

  /// Ouvre une page de l'application.
  final void Function(String route) open;
  final PushTransport transport;
  final String platform;
  final String appVersion;

  /// Affiche les alertes reçues application ouverte (désactivé dans les essais).
  final bool showLocal;

  final _local = FlutterLocalNotificationsPlugin();
  final _subs = <StreamSubscription<dynamic>>[];
  bool _ready = false;
  bool _signedIn = false;
  String? _registered;

  /// Dernier jeton envoyé au serveur (pour les essais).
  String? get registered => _registered;

  final _localReady = Completer<void>();

  /// Service en marche (écran Notifications : ce téléphone est-il inscrit ?).
  static PushService? current;

  /// Inscrit maintenant (après une autorisation donnée depuis l'écran Notifications).
  Future<void> registerNow() => auth.signedIn ? _enable() : Future.value();

  Future<void> start() async {
    current = this;
    // Notifications locales d'abord : elles servent aussi sans Firebase (nouvelle version).
    if (showLocal) {
      try {
        await _initLocal();
        _localReady.complete();
      } catch (_) {}
    }
    if (!await transport.init()) return;
    _ready = true;
    _subs.add(transport.tokenRefresh.listen((t) => unawaited(_register(t))));
    _subs.add(transport.foreground.listen(_onForeground));
    _subs.add(transport.opened.listen(_onOpened));
    final first = await transport.initial();
    if (first != null) _onOpened(first);
    _signedIn = auth.signedIn;
    auth.addListener(_onAuth);
    auth.addBeforeSignOut(_forgetOnServer);
    if (_signedIn) await _enable();
  }

  Future<void> _initLocal() async {
    const android = AndroidInitializationSettings('ic_stat_bee');
    await _local.initialize(
      settings: const InitializationSettings(android: android),
      onDidReceiveNotificationResponse: _onLocalTap,
    );
    // Application lancée par une notification (ou son bouton) alors qu'elle était fermée.
    final launch = await _local.getNotificationAppLaunchDetails();
    final resp = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp == true && resp != null) {
      _onLocalTap(resp);
    }
    final a = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final fr =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';
    for (final old in kOldChannels) {
      try {
        await a?.deleteNotificationChannel(channelId: old);
      } catch (_) {}
    }
    final vibrate = Int64List.fromList([0, 350, 200, 350]);
    await a?.createNotificationChannel(
      AndroidNotificationChannel(
        kChannelNormal,
        fr ? 'Alertes CORABEILLE' : 'CORABEILLE alerts',
        description: fr
            ? 'Commandes, livraisons, formations et annonces : bandeau, son et vibration'
            : 'Orders, deliveries, trainings and announcements: banner, sound and vibration',
        importance: Importance.high,
        enableVibration: true,
        vibrationPattern: vibrate,
        enableLights: true,
        ledColor: const Color(0xFFC49A4A),
      ),
    );
    await a?.createNotificationChannel(
      AndroidNotificationChannel(
        kChannelUrgent,
        fr ? 'Alertes urgentes' : 'Urgent alerts',
        description: fr
            ? 'Livreur à la porte, urgence abeilles, sécurité du compte'
            : 'Courier at the door, bee emergency, account security',
        importance: Importance.max,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 500, 200, 500, 200, 500]),
        enableLights: true,
        ledColor: const Color(0xFFC49A4A),
      ),
    );
    await a?.createNotificationChannel(
      AndroidNotificationChannel(
        kChannelQuiet,
        fr ? 'Notifications sans son' : 'Silent notifications',
        description: fr
            ? 'Quand le son est coupé dans vos réglages'
            : 'When sound is turned off in your settings',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ),
    );
  }

  void _onAuth() {
    final now = auth.signedIn;
    if (now == _signedIn) return;
    _signedIn = now;
    unawaited(now ? _enable() : _disable());
  }

  Future<void> _enable() async {
    try {
      await transport.requestPermission();
      final t = await transport.token();
      if (t != null) await _register(t);
    } catch (e) {
      debugPrint('[notifications] jeton indisponible : $e');
    }
  }

  /// Juste avant la déconnexion (session encore valide) : le serveur retire ce téléphone du compte
  /// (pushNativeUnregister), pour qu'aucune alerte de ce compte n'y arrive plus.
  Future<void> _forgetOnServer() async {
    final t = _registered;
    if (t == null || !_ready) return;
    try {
      await api.fn('pushNativeUnregister', {'token': t});
    } catch (e) {
      debugPrint('[notifications] retrait refusé : $e');
    }
  }

  /// Déconnexion : le jeton est aussi détruit chez Firebase (s'il n'a pas pu être retiré du
  /// serveur, celui-ci l'oublie au prochain envoi refusé). Le compte suivant reçoit un jeton neuf.
  Future<void> _disable() async {
    final t = _registered;
    _registered = null;
    if (t == null) return;
    try {
      await transport.deleteToken();
    } catch (_) {}
  }

  Future<void> _register(String token) async {
    if (!_ready || !auth.signedIn) return;
    if (token == _registered) return;
    final lang = WidgetsBinding.instance.platformDispatcher.locale;
    final locale = lang.countryCode == null || lang.countryCode!.isEmpty
        ? lang.languageCode
        : '${lang.languageCode}-${lang.countryCode}';
    try {
      await api.fn('pushNativeRegister', {
        'token': token,
        'platform': platform,
        if (RegExp(r'^[0-9A-Za-z.+-]{1,32}$').hasMatch(appVersion))
          'app_version': appVersion,
        if (RegExp(r'^[A-Za-z]{2,3}([_-][A-Za-z0-9]{2,8})?$').hasMatch(locale))
          'locale': locale,
      });
      _registered = token;
    } catch (e) {
      // 423 pour l'équipe sans vérification de sécurité : réessayé à la prochaine ouverture.
      debugPrint('[notifications] enregistrement refusé : $e');
    }
  }

  void _onForeground(RemoteMessage m) {
    unawaited(NotificationCount.instance.refresh());
    LiveSync.instance.emit('notifications');
    if (m.data['kind'] == 'incoming_call') {
      unawaited(showIncomingCall(m.data));
      return;
    }
    if (m.data['kind'] == 'call_cancel') {
      unawaited(cancelIncomingCall(m.data));
      return;
    }
    if (m.data['kind'] == 'app_update') {
      if (showLocal) unawaited(showUpdateNotification(m.data, plugin: _local));
      return;
    }
    final n = m.notification;
    if (n == null || !showLocal) return;
    final urgent = m.data['urgent'] == '1';
    final channel =
        m.notification?.android?.channelId ??
        (urgent ? kChannelUrgent : kChannelNormal);
    unawaited(
      _local.show(
        id: m.messageId.hashCode & 0x7fffffff,
        title: n.title,
        body: n.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            channel == kChannelUrgent
                ? 'Alertes urgentes'
                : channel == kChannelQuiet
                ? 'Notifications sans son'
                : 'Alertes CORABEILLE',
            icon: 'ic_stat_bee',
            color: const Color(0xFFC49A4A),
            importance: channel == kChannelQuiet
                ? Importance.low
                : urgent
                ? Importance.max
                : Importance.high,
            priority: channel == kChannelQuiet ? Priority.low : Priority.high,
            visibility: NotificationVisibility.public,
            category: urgent
                ? AndroidNotificationCategory.alarm
                : AndroidNotificationCategory.message,
            styleInformation: BigTextStyleInformation(n.body ?? ''),
          ),
        ),
        payload: notificationPayload(m.data['url'], m.data['nid']),
      ),
    );
  }

  /// Notification touchée dans la barre du téléphone : elle est marquée lue puis sa page s'ouvre.
  void _onOpened(RemoteMessage m) {
    final nid = '${m.data['nid'] ?? ''}';
    if (_isUuid(nid)) unawaited(markOpened(nid));
    open(routeForServerUrl(m.data['url']));
  }

  void _onLocalTap(NotificationResponse r) {
    if (r.actionId == kUpdateAction) {
      open('/maj');
      return;
    }
    final p = readNotificationPayload(r.payload);
    if (p.nid != null) unawaited(markOpened(p.nid!));
    open(routeForServerUrl(p.url));
  }

  /// Marque lue sur le serveur la notification ouverte depuis le téléphone.
  Future<void> markOpened(String nid) async {
    try {
      await api.fn('markNotificationsRead', {
        'ids': [nid],
      });
    } catch (_) {}
    unawaited(NotificationCount.instance.refresh());
  }

  /// Notification de l'application elle-même (ex. nouvelle version disponible).
  Future<void> showNotice(
    String title,
    String body, {
    String url = '/fil',
  }) async {
    if (!showLocal) return;
    await _localReady.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {},
    );
    if (!_localReady.isCompleted) return;
    await _local.show(
      id: title.hashCode & 0x7fffffff,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          kChannelNormal,
          'Alertes CORABEILLE',
          icon: 'ic_stat_bee',
          color: Color(0xFFC49A4A),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: url,
    );
  }

  void dispose() {
    if (current == this) current = null;
    auth.removeListener(_onAuth);
    auth.removeBeforeSignOut(_forgetOnServer);
    for (final s in _subs) {
      s.cancel();
    }
  }
}
