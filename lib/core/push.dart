// Notifications de l'application (propriétaire, 08/12/2026 : modules firebase_core,
// firebase_messaging, flutter_local_notifications ; projet Firebase « CORABEILLE » sans Google
// Analytics). Les mêmes alertes que sur le site (commandes, livraisons, urgences, annonces…)
// arrivent sur le téléphone, avec l'abeille dans la barre des notifications. Le serveur respecte
// les familles coupées et le son choisis dans Notifications (comme sur le site).
// Android seulement pour l'instant : iPhone et Mac attendent le compte Apple Developer ; sur
// Windows et Linux, Firebase n'envoie pas de notifications.
// Sans configuration Firebase (compilation d'essai), rien ne se passe et rien ne casse.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../api.dart';
import 'auth.dart';
import 'updates.dart';

/// Canaux Android (mêmes noms que le serveur, src/lib/fcm.server.ts).
const kChannelNormal = 'corabeille';
const kChannelUrgent = 'corabeille_urgent';
const kChannelQuiet = 'corabeille_discret';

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

/// Pont vers Firebase, remplaçable dans les essais.
abstract class PushTransport {
  Future<bool> init();
  Future<void> requestPermission();

  /// Demande un jeton ; il arrive par [registered] (et à chaque renouvellement).
  Future<void> register();
  Stream<String> get registered;

  /// Détruit le jeton chez Firebase (déconnexion).
  Future<void> unregister();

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

  @override
  Future<void> register() => _m.register();
  @override
  Stream<String> get registered => _m.onRegistered;
  @override
  Future<void> unregister() => _m.unregister();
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
  String? _known;

  /// Dernier jeton envoyé au serveur (pour les essais).
  String? get registered => _registered;

  Future<void> start() async {
    if (!await transport.init()) return;
    _ready = true;
    if (showLocal) await _initLocal();
    _subs.add(
      transport.registered.listen((t) {
        _known = t;
        unawaited(_register(t));
      }),
    );
    _subs.add(transport.foreground.listen(_onForeground));
    _subs.add(transport.opened.listen(_onOpened));
    final first = await transport.initial();
    if (first != null) _onOpened(first);
    _signedIn = auth.signedIn;
    auth.addListener(_onAuth);
    if (_signedIn) await _enable();
  }

  Future<void> _initLocal() async {
    const android = AndroidInitializationSettings('ic_stat_bee');
    await _local.initialize(
      settings: const InitializationSettings(android: android),
      onDidReceiveNotificationResponse: (r) => open(routeForServerUrl(r.payload)),
    );
    final a = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final fr = WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';
    await a?.createNotificationChannel(
      AndroidNotificationChannel(
        kChannelNormal,
        fr ? 'Notifications CORABEILLE' : 'CORABEILLE notifications',
        description: fr
            ? 'Commandes, livraisons, formations et annonces'
            : 'Orders, deliveries, trainings and announcements',
        importance: Importance.defaultImportance,
      ),
    );
    await a?.createNotificationChannel(
      AndroidNotificationChannel(
        kChannelUrgent,
        fr ? 'Alertes urgentes' : 'Urgent alerts',
        description: fr
            ? 'Livreur à la porte, urgence abeilles, sécurité du compte'
            : 'Courier at the door, bee emergency, account security',
        importance: Importance.high,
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
      final t = _known;
      if (t != null) await _register(t);
      await transport.register();
    } catch (e) {
      debugPrint('[notifications] jeton indisponible : $e');
    }
  }

  /// Déconnexion : le jeton est détruit chez Firebase ; le serveur l'oublie au prochain envoi.
  /// Le compte suivant sur ce téléphone reçoit un jeton neuf.
  Future<void> _disable() async {
    final t = _registered;
    _registered = null;
    _known = null;
    if (t == null) return;
    try {
      await transport.unregister();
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
    final n = m.notification;
    if (n == null || !showLocal) return;
    final urgent = m.data['urgent'] == '1';
    final channel = m.notification?.android?.channelId ??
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
                : 'Notifications CORABEILLE',
            icon: 'ic_stat_bee',
            color: const Color(0xFFC49A4A),
            importance: urgent ? Importance.high : Importance.defaultImportance,
            priority: urgent ? Priority.high : Priority.defaultPriority,
            styleInformation: BigTextStyleInformation(n.body ?? ''),
          ),
        ),
        payload: m.data['url'],
      ),
    );
  }

  void _onOpened(RemoteMessage m) => open(routeForServerUrl(m.data['url']));

  void dispose() {
    auth.removeListener(_onAuth);
    for (final s in _subs) {
      s.cancel();
    }
  }
}
