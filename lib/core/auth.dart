// Connexion de la personne (même compte que le site : Supabase Auth du projet CORABEILLE).
// La session est gardée dans le COFFRE SÉCURISÉ de l'appareil (Keychain sur iPhone/Mac,
// Keystore sur Android, coffre du système sur Windows/Linux), jamais en clair. Verrouillage
// facultatif par empreinte ou visage à l'ouverture de l'application.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'vault.dart';

/// Ce que l'application attend de la connexion (une version de test la remplace).
abstract class AuthService extends ChangeNotifier {
  bool get signedIn;
  String? get userId;
  Future<String?> token();
  Future<void> signInWithPassword(String email, String password);
  Future<void> sendPhoneCode(String phone);
  Future<void> verifyPhoneCode(String phone, String code);
  Future<void> signOut();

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
    _sub = _client.auth.onAuthStateChange.listen((_) => notifyListeners());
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

  @override
  Future<void> signInWithPassword(String email, String password) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Code envoyé par WhatsApp (ou SMS de secours) par le serveur, comme sur le site.
  @override
  Future<void> sendPhoneCode(String phone) =>
      _client.auth.signInWithOtp(phone: phone);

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
    await _client.auth.signOut();
    await _secure.delete(key: _bioKey);
  }

  @override
  Future<bool> biometricAvailable() async {
    try {
      return await _local.isDeviceSupported() &&
          await _local.canCheckBiometrics;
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
      return await _local.authenticate(localizedReason: reason);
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

/// Message lisible d'une erreur de connexion Supabase (en français, traduit à l'affichage).
String authErrorMessage(Object e) {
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
