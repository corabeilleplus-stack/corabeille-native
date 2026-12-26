// Connexion simulée pour les tests (aucun appel à Supabase).
import 'package:corabeille/core/auth.dart';

class FakeAuth extends AuthService {
  FakeAuth({bool signedIn = false}) : _in = signedIn;
  bool _in;
  String? lastPhone;
  @override
  bool get signedIn => _in;
  @override
  String? get userId => _in ? 'u1' : null;
  @override
  Future<String?> token() async => _in ? 'a.b.c' : null;
  @override
  Future<void> signInWithPassword(String email, String password) async {
    _in = true;
    notifyListeners();
  }

  String? lastSignupName;
  bool googleCalled = false;
  String? lastReset;

  @override
  Future<void> sendPhoneCode(
    String phone, {
    bool signup = false,
    String? lastName,
    String? firstNames,
  }) async {
    lastPhone = phone;
    if (signup) lastSignupName = '$firstNames $lastName';
  }

  @override
  Future<bool> signUpWithEmail(
    String email,
    String password,
    String lastName,
    String firstNames,
  ) async {
    lastSignupName = '$firstNames $lastName';
    return false;
  }

  @override
  Future<void> resetPassword(String email) async => lastReset = email;

  @override
  bool get googleAvailable => true;

  @override
  Future<void> signInWithGoogle() async => googleCalled = true;
  @override
  Future<void> verifyPhoneCode(String phone, String code) async {
    _in = true;
    notifyListeners();
  }

  String? lastTokenHash;
  @override
  Future<void> signInWithTokenHash(String tokenHash) async {
    lastTokenHash = tokenHash;
    _in = true;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    await runBeforeSignOut();
    _in = false;
    notifyListeners();
  }

  @override
  Future<bool> biometricAvailable() async => bioAvailable;
  bool bioAvailable = false;
  @override
  Future<bool> biometricEnabled() async => bioOn;
  bool bioOn = false;
  List<bool> unlockResults = [];
  int unlockCalls = 0;
  @override
  Future<void> setBiometric(bool on) async {}
  @override
  Future<bool> unlock(String reason) async {
    unlockCalls++;
    return unlockResults.isEmpty ? true : unlockResults.removeAt(0);
  }
}
