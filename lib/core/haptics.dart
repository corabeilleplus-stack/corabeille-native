// Retours tactiles (propriétaire, 10/12/2026 : « utiliser réellement les fonctions de
// l'appareil »). Toujours selon le réglage « Vibrations » de l'Affichage (actif par défaut).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'display.dart';

class Haptics {
  static bool _on(BuildContext? context) =>
      context == null || (DisplayScope.maybeOf(context)?.haptics ?? true);

  /// Choix, onglet, puce.
  static void tap(BuildContext? context) {
    if (_on(context)) HapticFeedback.selectionClick();
  }

  /// Action réussie (enregistrement, envoi).
  static void success(BuildContext? context) {
    if (_on(context)) HapticFeedback.mediumImpact();
  }

  /// Refus ou erreur.
  static void error(BuildContext? context) {
    if (_on(context)) HapticFeedback.vibrate();
  }

  /// Urgence (bouton SOS) : toujours ressentie, même si les vibrations d'interface sont coupées.
  static void alert() => HapticFeedback.heavyImpact();
}
