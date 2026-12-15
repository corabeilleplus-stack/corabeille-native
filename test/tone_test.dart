// Bandeaux d'état lisibles en thème sombre (incident du 15/12/2026, écran Producteurs › Preuves).
import 'dart:io';

import 'package:corabeille/ui/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('fond clair en thème clair, fond sombre en thème sombre', (tester) async {
    final seen = <Brightness, Color>{};
    for (final b in Brightness.values) {
      await tester.pumpWidget(
        Theme(
          data: ThemeData(brightness: b),
          child: Builder(
            builder: (c) {
              seen[b] = toneColor(c, Tone.ok);
              return const SizedBox();
            },
          ),
        ),
      );
    }
    expect(seen[Brightness.light]!.computeLuminance(), greaterThan(0.7));
    expect(seen[Brightness.dark]!.computeLuminance(), lessThan(0.1));
  });

  test('plus aucun fond clair fixe pour les bandeaux d\'état', () {
    final offenders = <String>[];
    for (final f in Directory('lib/screens').listSync().whereType<File>()) {
      final src = f.readAsStringSync();
      if (RegExp(r'color: (const )?Color\(0xFF(E6F4EA|FDECEA|FFF4DC|EAF6EC|E8F5E9)\)').hasMatch(src)) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
