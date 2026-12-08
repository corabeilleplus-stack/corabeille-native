// « Partager vers CORABEILLE » (propriétaire, 08/12/2026 : « l'appareil suggère aussi
// l'application dans les options de partage »). Un texte ou un lien partagé depuis une autre
// application ouvre un choix selon le profil : chercher dans la boutique, chercher une commande
// (administration, boutique), signaler un essaim avec ce texte. Rien n'est envoyé sans que la
// personne le confirme sur l'écran ouvert.
import 'dart:async';

import 'package:flutter/services.dart';

class ShareIn {
  ShareIn(this.onText);
  final void Function(String text) onText;
  static const _c = MethodChannel('corabeille/partage');

  Future<void> start() async {
    _c.setMethodCallHandler((call) async {
      if (call.method == 'recu') await _read();
    });
    await _read();
  }

  Future<void> _read() async {
    try {
      final t = await _c.invokeMethod<String>('lire');
      if (t != null && t.trim().isNotEmpty) onText(t.trim());
    } on MissingPluginException {
      // Ordinateur : pas de partage entrant.
    } catch (_) {}
  }
}
