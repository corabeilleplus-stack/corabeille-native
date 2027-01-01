// Type d'appareil (règle du propriétaire, 05/12/2026 : chaque profil travaille sur les appareils
// prévus pour lui). Téléphone = plus petit côté de l'écran < 600 points, sur Android ou iPhone.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'capabilities.dart';

enum DeviceForm { phone, tablet, desktop, tv, watch }

/// Télévision, dite par Android lui-même (canal « corabeille/appareil », MainActivity.kt), lue une
/// fois au lancement. Ni la taille ni la télécommande ne suffisent : une télévision Full HD mesure
/// 960 × 540 points (comme un téléphone couché) et Flutter n'annonce jamais la télécommande. Avant
/// le 01/01/2027, une vraie télévision était donc prise pour un téléphone : ni QR, ni code.
bool isTelevision = false;

Future<void> detectTelevision() async {
  if (kIsWeb || !Platform.isAndroid) return;
  try {
    isTelevision =
        await const MethodChannel('corabeille/appareil')
            .invokeMethod<bool>('television')
            .timeout(const Duration(seconds: 2)) ??
        false;
  } catch (_) {
    // ancienne version de la partie Android : appareil reconnu par sa taille
  }
}

DeviceForm deviceForm(BuildContext context) {
  if (isTelevision) return DeviceForm.tv;
  final size = MediaQuery.sizeOf(context);
  final shortest = size.shortestSide;
  if (kIsWeb) return DeviceForm.desktop;
  if (Platform.isAndroid || Platform.isIOS) {
    if (shortest < 300) return DeviceForm.watch;
    return shortest < 600 ? DeviceForm.phone : DeviceForm.tablet;
  }
  return DeviceForm.desktop;
}

/// Le livreur (et le technicien terrain) ne TRAVAILLE que sur l'application native d'un
/// téléphone ; ailleurs : consultation, et terminer une course déjà commencée.
bool canWorkOnThisDevice(BuildContext context) =>
    DeviceCaps.of(context).form == DeviceForm.phone;
