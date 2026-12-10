// Lecture NFC : un lien ou un texte NDEF donne le même contenu qu'un QR CORABEILLE.
import 'dart:convert' show utf8;
import 'dart:typed_data' show Uint8List;

import 'package:corabeille/core/nfc_reader.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_manager/ndef_record.dart';

Uint8List _b(List<int> v) => Uint8List.fromList(v);

void main() {
  test('lien NDEF (préfixe https://) : vérification de l\'article dans l\'application', () {
    final payload = _b([0x04, ...utf8.encode('corabeille.com/v/CB-7K3MQ-9ZX2P-M')]);
    final text = decodeNdef(TypeNameFormat.wellKnown, _b([0x55]), payload);
    expect(text, 'https://corabeille.com/v/CB-7K3MQ-9ZX2P-M');
    expect(understandScan(text!).value, '/verifier/CB7K3MQ9ZX2PM');
  });

  test('texte NDEF (langue fr) : code d\'article', () {
    final payload = _b([0x02, ...utf8.encode('fr'), ...utf8.encode('CB7K3MQ9ZX2PM')]);
    expect(decodeNdef(TypeNameFormat.wellKnown, _b([0x54]), payload), 'CB7K3MQ9ZX2PM');
  });

  test('autre type d\'étiquette : ignoré', () {
    expect(decodeNdef(TypeNameFormat.media, _b(utf8.encode('image/png')), _b([1, 2, 3])), isNull);
    expect(decodeNdef(TypeNameFormat.wellKnown, _b([0x54]), _b([0x3f])), isNull);
  });
}
