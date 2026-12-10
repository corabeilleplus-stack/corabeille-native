// Type d'appareil (règle du propriétaire, 05/12/2026 : chaque profil travaille sur les appareils
// prévus pour lui). Téléphone = plus petit côté de l'écran < 600 points, sur Android ou iPhone.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'capabilities.dart';

enum DeviceForm { phone, tablet, desktop, tv, watch }

DeviceForm deviceForm(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final shortest = size.shortestSide;
  if (kIsWeb) return DeviceForm.desktop;
  if (Platform.isAndroid || Platform.isIOS) {
    if (shortest < 300) return DeviceForm.watch;
    // Android TV : grand écran sans toucher (la télécommande navigue au clavier).
    if (Platform.isAndroid &&
        shortest >= 600 &&
        MediaQuery.of(context).navigationMode == NavigationMode.directional) {
      return DeviceForm.tv;
    }
    return shortest < 600 ? DeviceForm.phone : DeviceForm.tablet;
  }
  return DeviceForm.desktop;
}

/// Le livreur (et le technicien terrain) ne TRAVAILLE que sur l'application native d'un
/// téléphone ; ailleurs : consultation, et terminer une course déjà commencée.
bool canWorkOnThisDevice(BuildContext context) =>
    DeviceCaps.of(context).form == DeviceForm.phone;
