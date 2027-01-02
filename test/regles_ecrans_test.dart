import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Garde-fous communs à tous les écrans.
void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('chaque bouton à icône seule a un nom lu par le lecteur d\'écran', () {
    final missing = <String>[];
    final start = RegExp(r'\bIconButton(\.\w+)?\(');
    for (final f in files.where((f) => !f.path.endsWith('theme.dart'))) {
      final text = f.readAsStringSync();
      for (final m in start.allMatches(text)) {
        var depth = 1;
        var i = m.end;
        while (i < text.length && depth > 0) {
          if (text[i] == '(') depth++;
          if (text[i] == ')') depth--;
          i++;
        }
        final body = text.substring(m.end, i);
        if (!body.contains('tooltip:') && !body.contains('semanticLabel:')) {
          missing.add('${f.path}:${'\n'.allMatches(text.substring(0, m.start)).length + 1}');
        }
      }
    }
    expect(missing, isEmpty);
  });

  test('couleurs d\'état et arrondis : valeurs de la charte seulement', () {
    final status = RegExp(r'Color\(0xFF(C62828|2E7D32)\)|Colors\.(green|amber)\.shade');
    final radius = RegExp(r'\.circular\((4|8|10|12|14|16|20)\)');
    final wrong = [
      for (final f in files)
        if (!RegExp(r'theme\.dart|_pdf\.dart|miellerie').hasMatch(f.path) &&
            (status.hasMatch(f.readAsStringSync()) || radius.hasMatch(f.readAsStringSync())))
          f.path,
    ];
    expect(wrong, isEmpty);
  });
}
