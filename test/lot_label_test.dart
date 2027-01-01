// Étiquettes internes de la miellerie : nombre de feuilles selon la première place libre.
import 'dart:io';
import 'dart:typed_data';

import 'package:corabeille/core/lot_label_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('feuille entamée, puis suite sur une autre feuille', () async {
    Future<int> pages(int copies, int first) async {
      final pdf = await buildLotLabels(
        code: 'V-000001',
        lines: const ['Miel en vrac', '12,4 kg', '1 janv. 2027', 'Code du contenant : MAT-1', 'Rucher nord, Rucher sud…'],
        copies: copies,
        first: first,
        fonts: (pw.Font.ttf(_font('Regular')), pw.Font.ttf(_font('Bold'))),
      );
      final out = Platform.environment['CB_LABEL_OUT'];
      if (out != null) File('$out/etiquette-$copies-$first.pdf').writeAsBytesSync(pdf);
      return RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length;
    }

    expect(await pages(1, 8), 1);
    expect(await pages(8, 1), 1);
    expect(await pages(3, 7), 2);
  });
}

ByteData _font(String name) => ByteData.sublistView(File('assets/fonts/AtkinsonHyperlegible-$name.ttf').readAsBytesSync());
