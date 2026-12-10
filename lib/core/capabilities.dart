// Ressources de l'appareil (règle du propriétaire, 10/12/2026) : l'application s'adapte à ce que
// l'appareil peut vraiment faire, pour chaque profil. Un écran ne montre jamais une action que
// l'appareil ne sait pas faire ; il propose à la place le moyen prévu pour cet appareil.
//
// - Téléphone et tablette : caméra et micro intégrés (scanner, photo, direct avec la caméra,
//   partage de l'écran) ; pas de diffusion à plusieurs sources (OBS et autres) : trop lourd.
// - Ordinateur : on ne scanne pas avec la caméra de l'ordinateur ; on scanne avec une douchette
//   (USB ou Bluetooth, elle tape le code comme un clavier), un téléphone jumelé, une caméra
//   branchée (là où le système la gère) ou la saisie. Les directs passent par OBS ou un autre
//   logiciel ou appareil externe (plusieurs caméras, partage d'écran), avec les clés de diffusion.
// - Télévision et montre : regarder et recevoir les alertes ; ni scan, ni studio, ni photo.
//
// Chaque écran lit `DeviceCaps.of(context)` ; aucun écran ne refait sa propre détection.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart';

import 'device.dart';

class DeviceCaps {
  const DeviceCaps({
    required this.form,
    required this.cameraScan,
    required this.externalCameraScan,
    required this.keyboardScanner,
    required this.pairedPhoneScan,
    required this.takePhoto,
    required this.liveCamera,
    required this.liveScreenShare,
    required this.liveEncoder,
    required this.liveStudio,
    required this.phoneCalls,
  });

  final DeviceForm form;

  /// Scanner avec la caméra intégrée (téléphone, tablette).
  final bool cameraScan;

  /// Scanner avec une caméra branchée sur l'ordinateur, là où le module de scan la gère (Mac).
  final bool externalCameraScan;

  /// Douchette USB ou Bluetooth : elle tape le code puis « Entrée », comme un clavier.
  final bool keyboardScanner;

  /// Le téléphone de la même personne scanne pour cet appareil.
  final bool pairedPhoneScan;

  /// Prendre une photo avec l'appareil (sinon : choisir un fichier ou une image).
  final bool takePhoto;

  /// Diffuser un direct avec la caméra et le micro de l'appareil.
  final bool liveCamera;

  /// Diffuser l'écran de l'appareil.
  final bool liveScreenShare;

  /// Diffuser avec OBS ou un autre logiciel ou appareil externe (clés de diffusion, profil OBS).
  final bool liveEncoder;

  /// Gérer les directs (créer, suivre, modérer, relais vers les réseaux).
  final bool liveStudio;

  /// Composer un numéro (sinon : le numéro est montré à recopier).
  final bool phoneCalls;

  /// Un moyen de scanner existe sur cet appareil.
  bool get canScan => cameraScan || externalCameraScan || keyboardScanner || pairedPhoneScan;

  static DeviceCaps? _override;

  /// Essais : impose les ressources d'un appareil (null = détection réelle).
  @visibleForTesting
  static set debugOverride(DeviceCaps? caps) => _override = caps;

  static DeviceCaps of(BuildContext context) {
    final o = _override;
    if (o != null) return o;
    return forDevice(deviceForm(context), mac: !kIsWeb && Platform.isMacOS);
  }

  static DeviceCaps forDevice(DeviceForm form, {bool mac = false}) {
    switch (form) {
      case DeviceForm.phone:
      case DeviceForm.tablet:
        return DeviceCaps(
          form: form,
          cameraScan: true,
          externalCameraScan: false,
          keyboardScanner: form == DeviceForm.tablet,
          pairedPhoneScan: false,
          takePhoto: true,
          liveCamera: true,
          liveScreenShare: true,
          liveEncoder: false,
          liveStudio: true,
          phoneCalls: form == DeviceForm.phone,
        );
      case DeviceForm.desktop:
        return DeviceCaps(
          form: form,
          cameraScan: false,
          externalCameraScan: mac,
          keyboardScanner: true,
          pairedPhoneScan: true,
          takePhoto: false,
          liveCamera: false,
          liveScreenShare: false,
          liveEncoder: true,
          liveStudio: true,
          phoneCalls: false,
        );
      case DeviceForm.tv:
      case DeviceForm.watch:
        return DeviceCaps(
          form: form,
          cameraScan: false,
          externalCameraScan: false,
          keyboardScanner: false,
          pairedPhoneScan: false,
          takePhoto: false,
          liveCamera: false,
          liveScreenShare: false,
          liveEncoder: false,
          liveStudio: false,
          phoneCalls: false,
        );
    }
  }

  static DeviceCaps get phone => forDevice(DeviceForm.phone);
  static DeviceCaps get tablet => forDevice(DeviceForm.tablet);
  static DeviceCaps get desktop => forDevice(DeviceForm.desktop);
  static DeviceCaps get tv => forDevice(DeviceForm.tv);
}
