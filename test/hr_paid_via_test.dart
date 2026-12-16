// Paie et cotisations marquées payées (0191) : moyen de paiement (virement, Mobile Money,
// espèces) et référence d'au moins 3 caractères, comme sur le site.
import 'dart:ui';

import 'package:corabeille/screens/staff_personnel.dart';
import 'package:flutter/widgets.dart' show Builder, Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show ElevatedButton, FilledButton, GlobalMaterialLocalizations, MaterialApp, Scaffold, showDialog, Text;

void main() {
  testWidgets('moyen choisi et référence renvoyés ; référence trop courte refusée', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    (String, String)? result;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showDialog<(String, String)>(
                context: context,
                builder: (_) => const PaidViaDialog(title: 'Marquer payé'),
              );
            },
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('hr-paid-ref')), 'AB');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('hr-paid-ok'))).onPressed, isNull);
    await tester.tap(find.text('Mobile Money'));
    await tester.enterText(find.byKey(const Key('hr-paid-ref')), 'MOMO-7781');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hr-paid-ok')));
    await tester.pumpAndSettle();
    expect(result, ('momo', 'MOMO-7781'));
  });
}
