// Bulle abeille sur tout le téléphone (propriétaire, 08/12/2026 : « l'application travaille en
// superposition », accord pour le module flutter_overlay_window). Quand la personne quitte
// CORABEILLE, une petite abeille reste au-dessus des autres applications (comme les bulles de
// discussion) : la toucher ouvre un menu (ouvrir CORABEILLE, urgence abeilles, masquer).
// Elle disparaît quand CORABEILLE revient au premier plan (une seule bulle à la fois).
// Android seulement ; autorisation « Afficher par-dessus d'autres applis » demandée à
// l'activation (Affichage → Bulle abeille sur tout le téléphone).
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import 'display.dart';

bool get phoneBubbleSupported {
  if (kIsWeb) return false;
  try {
    return Platform.isAndroid;
  } catch (_) {
    return false;
  }
}

/// Taille de la bulle repliée (dp).
const kBubbleSize = 64;

Future<bool> phoneBubbleAllowed() async {
  if (!phoneBubbleSupported) return false;
  try {
    return await FlutterOverlayWindow.isPermissionGranted();
  } catch (_) {
    return false;
  }
}

/// Demande l'autorisation Android ; true si elle est accordée.
Future<bool> askPhoneBubble() async {
  if (!phoneBubbleSupported) return false;
  try {
    if (await FlutterOverlayWindow.isPermissionGranted()) return true;
    return await FlutterOverlayWindow.requestPermission() == true;
  } catch (_) {
    return false;
  }
}

class PhoneBubble {
  PhoneBubble(this.display);
  final DisplayPrefs display;
  AppLifecycleListener? _life;

  void start() {
    if (!phoneBubbleSupported) return;
    _life = AppLifecycleListener(
      onHide: () => unawaited(_show()),
      onResume: () => unawaited(_hide()),
    );
    unawaited(_hide());
  }

  Future<void> _show() async {
    if (!display.phoneBubble || !await phoneBubbleAllowed()) return;
    try {
      if (await FlutterOverlayWindow.isActive()) return;
      await FlutterOverlayWindow.showOverlay(
        width: kBubbleSize,
        height: kBubbleSize,
        alignment: OverlayAlignment.centerRight,
        enableDrag: true,
        positionGravity: PositionGravity.auto,
        flag: OverlayFlag.defaultFlag,
        overlayTitle: 'CORABEILLE',
        overlayContent: 'Bulle abeille active',
        notificationIcon: 'ic_stat_bee',
        visibility: NotificationVisibility.visibilityPublic,
      );
    } catch (e) {
      debugPrint('[bulle] affichage impossible : $e');
    }
  }

  Future<void> _hide() async {
    try {
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.closeOverlay();
      }
    } catch (_) {}
  }

  void dispose() => _life?.dispose();
}
