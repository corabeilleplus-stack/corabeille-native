// Lecture NFC (propriétaire, 10/12/2026 : étiquettes des pots, carte CORABEILLE). Une étiquette
// ou une carte NFC porte le même contenu qu'un QR CORABEILLE (code d'article, lien
// corabeille.com/v/…, lien de jumelage…) : le Scanner la traite exactement comme un QR. Lecture
// seule : l'application n'écrit jamais sur une étiquette. Téléphone et tablette seulement
// (lib/core/capabilities.dart) ; sans puce NFC ou NFC coupé, rien ne change.
import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io' show Platform;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';
import 'package:nfc_manager/nfc_manager_ios.dart';

/// Préfixes des liens NDEF (« URI Record Type Definition », code 0 à 35).
const _uriPrefixes = [
  '', 'http://www.', 'https://www.', 'http://', 'https://', 'tel:', 'mailto:',
  'ftp://anonymous:anonymous@', 'ftp://ftp.', 'ftps://', 'sftp://', 'smb://', 'nfs://', 'ftp://',
  'dav://', 'news:', 'telnet://', 'imap:', 'rtsp://', 'urn:', 'pop:', 'sip:', 'sips:', 'tftp:',
  'btspp://', 'btl2cap://', 'btgoep://', 'tcpobex://', 'irdaobex://', 'file://', 'urn:epc:id:',
  'urn:epc:tag:', 'urn:epc:pat:', 'urn:epc:raw:', 'urn:epc:', 'urn:nfc:',
];

/// Texte lisible d'un enregistrement NDEF : lien (« U ») ou texte (« T ») ; sinon null.
@visibleForTesting
String? decodeNdef(TypeNameFormat tnf, Uint8List type, Uint8List payload) {
  if (tnf == TypeNameFormat.wellKnown && type.length == 1 && payload.isNotEmpty) {
    if (type[0] == 0x55) {
      final code = payload[0];
      final rest = utf8.decode(payload.sublist(1), allowMalformed: true);
      return code < _uriPrefixes.length ? '${_uriPrefixes[code]}$rest' : rest;
    }
    if (type[0] == 0x54) {
      final langLen = payload[0] & 0x3f;
      if (1 + langLen > payload.length) return null;
      return utf8.decode(payload.sublist(1 + langLen), allowMalformed: true);
    }
  }
  if (tnf == TypeNameFormat.absoluteUri) return utf8.decode(type, allowMalformed: true);
  return null;
}

String? _firstText(NdefMessage? m) {
  for (final r in m?.records ?? const <NdefRecord>[]) {
    final t = decodeNdef(r.typeNameFormat, r.type, r.payload)?.trim();
    if (t != null && t.isNotEmpty && t.length <= 500) return t;
  }
  return null;
}

class NfcReader {
  NfcReader._();
  static final instance = NfcReader._();
  bool _running = false;

  /// NFC présent et allumé sur cet appareil.
  Future<bool> available() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
    try {
      return await NfcManager.instance.checkAvailability() == NfcAvailability.enabled;
    } catch (_) {
      return false;
    }
  }

  /// Écoute les étiquettes tant que l'écran est ouvert ; [onText] reçoit leur contenu.
  Future<bool> start(void Function(String text) onText, {String? iosMessage}) async {
    if (_running || !await available()) return false;
    _running = true;
    try {
      await NfcManager.instance.startSession(
        pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
        alertMessageIos: iosMessage,
        invalidateAfterFirstReadIos: false,
        onDiscovered: (tag) {
          final msg = Platform.isAndroid ? NdefAndroid.from(tag)?.cachedNdefMessage : NdefIos.from(tag)?.cachedNdefMessage;
          final text = _firstText(msg);
          if (text != null) onText(text);
        },
      );
      return true;
    } catch (_) {
      _running = false;
      return false;
    }
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }
}
