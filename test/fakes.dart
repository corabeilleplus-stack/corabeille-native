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

  @override
  Future<void> sendPhoneCode(String phone) async => lastPhone = phone;
  @override
  Future<void> verifyPhoneCode(String phone, String code) async {
    _in = true;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _in = false;
    notifyListeners();
  }

  @override
  Future<bool> biometricAvailable() async => false;
  @override
  Future<bool> biometricEnabled() async => false;
  @override
  Future<void> setBiometric(bool on) async {}
  @override
  Future<bool> unlock(String reason) async => true;
}
