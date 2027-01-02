// Registre de parité : chaque route citée existe, chaque page de l'application a un point d'entrée.
import 'dart:io';

import 'package:corabeille/core/parity.dart';
import 'package:corabeille/strings.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> _routes() => {
  for (final m in RegExp(r"path:\s*'(/[^']*)'").allMatches(File('lib/main.dart').readAsStringSync())) m[1]!,
};

void main() {
  test('une ligne par page du site, sans doublon', () {
    final web = [for (final e in kParity) e.web];
    expect(web.toSet().length, web.length);
    expect(web.length, greaterThanOrEqualTo(148));
  });

  test('chaque route citée existe dans l\'application', () {
    final routes = _routes();
    expect([for (final e in kParity) if (e.native.isNotEmpty && !routes.contains(e.native)) '${e.web} → ${e.native}'], isEmpty);
  });

  test('chaque écart restant est expliqué, chaque page présente a sa route', () {
    for (final e in kParity) {
      if (e.presence == Presence.full) {
        expect(e.gap, isEmpty, reason: e.web);
      } else {
        expect(e.gap, isNotEmpty, reason: e.web);
      }
      if (e.presence != Presence.absent) expect(e.native, isNotEmpty, reason: e.web);
      if (e.presence == Presence.absent) expect(e.decision, ParityDecision.webOnly, reason: e.web);
    }
  });

  test('aucune page critique absente, sauf celle ouverte par le client dans son navigateur', () {
    expect([for (final e in kParity) if (e.priority == ParityPriority.p0 && e.presence == Presence.absent) e.web], ['/payer']);
  });

  test('les renvois vers le site ont un texte en français et en anglais', () {
    for (final lang in ['fr', 'en']) {
      final s = S(lang);
      for (final a in kSiteOnlyActions) {
        expect(s.has(a.label), isTrue, reason: '$lang ${a.label}');
        expect(a.path, startsWith('/'));
      }
    }
  });

  test('aucun écran orphelin : chaque route est ouverte depuis un autre endroit', () {
    final src = StringBuffer();
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('parity.dart')) continue;
      var text = f.readAsStringSync();
      if (f.path.endsWith('main.dart')) text = text.replaceAll(RegExp(r"path:\s*'/[^']*'"), '');
      src.writeln(text);
    }
    final all = src.toString();
    final orphans = <String>[];
    for (final r in _routes()) {
      final i = r.indexOf('/:');
      final found = i < 0
          ? RegExp("['\"]${RegExp.escape(r)}[?'\"]").hasMatch(all)
          : all.contains('${r.substring(0, i)}/\$') || all.contains("'${r.substring(0, i)}/'");
      if (!found) orphans.add(r);
    }
    expect(orphans, isEmpty);
  });
}
