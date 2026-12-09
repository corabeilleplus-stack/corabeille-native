// Image flottante (propriétaire, 09/12/2026 : « pop image pour les live et lecture de vidéo »).
// Android 8+ : la vidéo en lecture continue dans une petite fenêtre au-dessus des autres
// applications, en appuyant sur le bouton ou simplement en quittant l'application.
// Canal « corabeille/pip » (MainActivity.kt). Ailleurs (iPhone, ordinateur) : sans effet.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class Pip {
  Pip._();
  static final instance = Pip._();

  static const _ch = MethodChannel('corabeille/pip');
  bool _wired = false;

  /// Vrai tant que l'application est affichée en image flottante.
  final active = ValueNotifier<bool>(false);

  bool get _android {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  void _wire() {
    if (_wired || !_android) return;
    _wired = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'change') active.value = call.arguments == true;
    });
  }

  Future<bool> possible() async {
    if (!_android) return false;
    _wire();
    try {
      return await _ch.invokeMethod<bool>('possible') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> enter() async {
    if (!_android) return false;
    _wire();
    try {
      return await _ch.invokeMethod<bool>('entrer') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Vidéo en lecture : l'image flottante s'ouvre toute seule en quittant l'application.
  Future<void> auto(bool on, {int width = 16, int height = 9}) async {
    if (!_android) return;
    _wire();
    try {
      await _ch.invokeMethod('auto', {'actif': on, 'largeur': width, 'hauteur': height});
    } catch (_) {}
  }
}
