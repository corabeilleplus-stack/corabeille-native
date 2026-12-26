// Connexion de la personne (même compte que le site : Supabase Auth du projet CORABEILLE).
// La session est gardée dans le COFFRE SÉCURISÉ de l'appareil (Keychain sur iPhone/Mac,
// Keystore sur Android, coffre du système sur Windows/Linux), jamais en clair. Verrouillage
// facultatif par empreinte ou visage à l'ouverture de l'application.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' show Random;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'ids.dart';
import 'live_sync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api.dart' show kServer;
import 'config.dart';
import 'vault.dart';

/// Ce que l'application attend de la connexion (une version de test la remplace).
abstract class AuthService extends ChangeNotifier {
  /// Tâches à faire juste avant la déconnexion, tant que la session est encore valide (par exemple
  /// retirer le jeton de notifications du compte sur le serveur). Chacune a 4 s au plus ; un échec
  /// n'empêche jamais la déconnexion.
  final _beforeSignOut = <Future<void> Function()>[];
  void addBeforeSignOut(Future<void> Function() task) => _beforeSignOut.add(task);
  void removeBeforeSignOut(Future<void> Function() task) => _beforeSignOut.remove(task);

  @protected
  Future<void> runBeforeSignOut() async {
    for (final task in List.of(_beforeSignOut)) {
      try {
        await task().timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
  }

  bool get signedIn;
  String? get userId;
  Future<String?> token();
  Future<void> signInWithPassword(String email, String password);

  /// Code par téléphone ; [signup] crée le compte (nom et prénoms requis), comme le site.
  Future<void> sendPhoneCode(
    String phone, {
    bool signup = false,
    String? lastName,
    String? firstNames,
  });
  Future<void> verifyPhoneCode(String phone, String code);

  /// Création par e-mail : vrai si la personne est connectée tout de suite, faux s'il faut
  /// d'abord confirmer l'e-mail.
  Future<bool> signUpWithEmail(
    String email,
    String password,
    String lastName,
    String firstNames,
  );
  Future<void> resetPassword(String email);

  /// « Continuer avec Google » (navigateur du système puis retour dans l'application).
  bool get googleAvailable;
  Future<void> signInWithGoogle();

  /// Connexion de l'équipe (comptes de gestion) : session remise par le serveur après l'accord
  /// donné avec l'empreinte dans la page de gestion (liaison d'appareil, comme WhatsApp Web).
  Future<void> signInWithTokenHash(String tokenHash);
  Future<void> signOut();

  /// Photo du profil (photo ou couverture) : envoyée dans le dossier de la personne
  /// (`media/compte/profile/…`), comme le site ; rend l'adresse signée à enregistrer avec
  /// profileUpdate (le serveur n'accepte que ce dossier).
  Future<String> uploadProfilePhoto(Uint8List bytes, {required String ext, required String contentType}) =>
      throw UnsupportedError('upload');

  /// Verrouillage par empreinte ou visage (réglage de la personne, gardé sur l'appareil).
  Future<bool> biometricAvailable();
  Future<bool> biometricEnabled();
  Future<void> setBiometric(bool on);
  Future<bool> unlock(String reason);
}

const _vault = FlutterSecureStorage();

/// Accès au coffre seulement s'il est utilisable (voir core/vault.dart) ; sinon rien n'est lu
/// ni écrit, et la session reste en mémoire comme prévu.
class _Secure {
  const _Secure();
  Future<String?> read({required String key}) async =>
      await vaultUsable() ? _vault.read(key: key) : null;
  Future<void> write({required String key, required String value}) async {
    if (await vaultUsable()) await _vault.write(key: key, value: value);
  }

  Future<void> delete({required String key}) async {
    if (await vaultUsable()) await _vault.delete(key: key);
  }
}

const _secure = _Secure();

/// Stockage de la session Supabase dans le coffre sécurisé. Si le coffre du système refuse
/// (Mac non signé, Linux sans trousseau), la session reste en mémoire le temps de l'ouverture :
/// la connexion marche, il faudra seulement se reconnecter au prochain lancement.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage();
  static const _key = 'corabeille.session';
  String? _memory;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() async {
    try {
      return await _secure.read(key: _key) ?? _memory;
    } catch (_) {
      return _memory;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    _memory = persistSessionString;
    try {
      await _secure.write(key: _key, value: persistSessionString);
    } catch (_) {}
  }

  @override
  Future<void> removePersistedSession() async {
    _memory = null;
    try {
      await _secure.delete(key: _key);
    } catch (_) {}
  }
}

class SupabaseAuthService extends AuthService {
  SupabaseAuthService._(this._client) {
    // Synchronisation instantanée : suit le compte connecté (core/live_sync.dart).
    LiveSync.instance.attach(_client);
    _sub = _client.auth.onAuthStateChange.listen((_) {
      LiveSync.instance.attach(_client);
      notifyListeners();
    });
  }

  /// Ouvre Supabase (une seule fois au démarrage).
  static Future<SupabaseAuthService> open() async {
    await Supabase.initialize(
      url: kSupabaseUrl,
      publishableKey: kSupabasePublishableKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureSessionStorage(),
      ),
    );
    return SupabaseAuthService._(Supabase.instance.client);
  }

  final SupabaseClient _client;
  late final StreamSubscription<AuthState> _sub;
  final _local = LocalAuthentication();
  static const _bioKey = 'corabeille.biometric';

  @override
  Future<String> uploadProfilePhoto(Uint8List bytes, {required String ext, required String contentType}) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('signed_out');
    final path = '$uid/profile/${newUuid()}.$ext';
    final bucket = _client.storage.from('media');
    await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType));
    // Même durée que le site (10 ans) : l'adresse est gardée sur le profil.
    return bucket.createSignedUrl(path, 60 * 60 * 24 * 365 * 10);
  }

  @override
  bool get signedIn => _client.auth.currentSession != null;
  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<String?> token() async {
    var s = _client.auth.currentSession;
    if (s == null) return null;
    if (s.isExpired) {
      try {
        s = (await _client.auth.refreshSession()).session;
      } catch (_) {
        return null;
      }
    }
    return s?.accessToken;
  }

  /// Les gestes protégés par captcha sur le site passent par le serveur corabeille.com
  /// (/api/app/v1/auth/…), qui applique ses propres limites (accord du propriétaire, 08/12/2026).
  Future<Map<String, dynamic>> _server(
    String action,
    Map<String, Object?> body,
  ) async {
    http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('$kServer/api/app/v1/auth/$action'),
            headers: {
              'content-type': 'application/json',
              'accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const AuthFailure('Connexion impossible pour le moment.');
    }
    Map<String, dynamic> j = const {};
    try {
      final d = jsonDecode(utf8.decode(res.bodyBytes));
      if (d is Map<String, dynamic>) j = d;
    } catch (_) {}
    if (res.statusCode != 200 || j['ok'] != true) {
      throw AuthFailure(
        j['error'] is String
            ? j['error'] as String
            : 'Connexion impossible pour le moment.',
      );
    }
    return j;
  }

  Future<void> _useSession(Map<String, dynamic> j) async {
    final s = j['session'];
    if (s is Map && s['refresh_token'] is String) {
      await _client.auth.setSession(s['refresh_token'] as String);
    }
  }

  @override
  Future<void> signInWithPassword(String email, String password) async {
    await _useSession(
      await _server('connexion', {'email': email.trim(), 'password': password}),
    );
  }

  /// Code envoyé par WhatsApp (ou SMS de secours) par le serveur, comme sur le site.
  @override
  Future<void> sendPhoneCode(
    String phone, {
    bool signup = false,
    String? lastName,
    String? firstNames,
  }) async {
    await _server('code', {
      'phone': phone,
      if (signup) 'signup': true,
      if (signup) 'last_name': lastName?.trim(),
      if (signup) 'first_names': firstNames?.trim(),
      // Création : l'écran n'envoie qu'une fois la case des règles cochée (preuve gardée).
      if (signup) 'legal': true,
    });
  }

  @override
  Future<bool> signUpWithEmail(
    String email,
    String password,
    String lastName,
    String firstNames,
  ) async {
    final j = await _server('inscription', {
      'email': email.trim(),
      'password': password,
      'last_name': lastName.trim(),
      'first_names': firstNames.trim(),
      'legal': true, // case des règles cochée (le bouton reste grisé sans elle)
    });
    await _useSession(j);
    return j['session'] != null;
  }

  @override
  Future<void> resetPassword(String email) async {
    await _server('oubli', {'email': email.trim()});
  }

  /// Google par le navigateur du système (flux PKCE, sans captcha) puis retour par le lien
  /// com.corabeille.app://login-callback. Téléphone, tablette et Mac ; sur Windows et Linux,
  /// le retour dans l'application n'est pas encore branché.
  @override
  bool get googleAvailable {
    try {
      return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    if (Platform.isAndroid) return _googleNativeSignIn(_client);
    final ok = await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kAuthRedirect,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
    if (!ok) {
      throw const AuthFailure('Connexion Google impossible pour le moment.');
    }
  }

  @override
  Future<void> signInWithTokenHash(String tokenHash) async {
    await _client.auth.verifyOTP(
      type: OtpType.magiclink,
      tokenHash: tokenHash,
    );
  }

  @override
  Future<void> verifyPhoneCode(String phone, String code) async {
    await _client.auth.verifyOTP(
      type: OtpType.sms,
      phone: phone,
      token: code.trim(),
    );
  }

  @override
  Future<void> signOut() async {
    await runBeforeSignOut();
    await _client.auth.signOut();
    await _secure.delete(key: _bioKey);
  }

  @override
  Future<bool> biometricAvailable() async {
    try {
      // Empreinte, visage OU code / schéma de l'appareil : il suffit que l'appareil sache
      // vérifier la personne (avant, un téléphone sans empreinte enregistrée n'avait rien).
      return await _local.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> biometricEnabled() async =>
      (await _secure.read(key: _bioKey)) == '1';

  @override
  Future<void> setBiometric(bool on) async {
    if (on) {
      await _secure.write(key: _bioKey, value: '1');
    } else {
      await _secure.delete(key: _bioKey);
    }
    notifyListeners();
  }

  @override
  Future<bool> unlock(String reason) async {
    try {
      return await _local.authenticate(
        localizedReason: reason,
        // Le code ou le schéma de l'appareil est accepté si l'empreinte ou le visage échoue.
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Google sur Android : sélecteur de compte du téléphone (affiche « CORABEILLE », sans page web
/// ni adresse Supabase), puis jeton d'identité vérifié par Supabase. Un nonce aléatoire lie le
/// jeton à cette demande.
/// (Google ne prend le nonce qu'à l'initialisation, faite une fois par lancement.)
String? _googleNonce;

Future<void> _googleNativeSignIn(SupabaseClient client) async {
  final g = GoogleSignIn.instance;
  if (_googleNonce == null) {
    final raw = base64Url.encode(
      List<int>.generate(32, (_) => _rng.nextInt(256)),
    );
    await g.initialize(
      serverClientId: kGoogleWebClientId,
      nonce: sha256.convert(utf8.encode(raw)).toString(),
    );
    _googleNonce = raw;
  }
  final raw = _googleNonce!;
  GoogleSignInAccount account;
  try {
    account = await g.authenticate();
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled) {
      throw const AuthFailure('Connexion Google annulée.');
    }
    throw const AuthFailure('Connexion Google impossible pour le moment.');
  }
  final idToken = account.authentication.idToken;
  if (idToken == null) {
    throw const AuthFailure('Connexion Google impossible pour le moment.');
  }
  await client.auth.signInWithIdToken(
    provider: OAuthProvider.google,
    idToken: idToken,
    nonce: raw,
  );
}

final _rng = Random.secure();

/// Erreur renvoyée par le serveur, déjà rédigée en français lisible.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Message lisible d'une erreur de connexion Supabase (en français, traduit à l'affichage).
String authErrorMessage(Object e) {
  if (e is AuthFailure) return e.message;
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) {
      return 'Adresse e-mail ou mot de passe incorrect.';
    }
    if (m.contains('expired') || m.contains('invalid') && m.contains('otp')) {
      return 'Code expiré ou incorrect : demandez un nouveau code.';
    }
    if (m.contains('rate') || m.contains('too many')) {
      return 'Trop de tentatives : patientez une minute.';
    }
    return e.message;
  }
  return 'Connexion impossible pour le moment.';
}
