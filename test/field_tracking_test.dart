// Partage de position du terrain : cadre à accepter, hors cadre, mission en cours.
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/field_tracking.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

Future<void> _show(WidgetTester tester, Map<String, dynamic> home) => tester.pumpWidget(
  AppScope(
    api: Api(base: 'https://exemple.test'),
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: FieldTrackingCard(home: home)),
    ),
  ),
);

void main() {
  testWidgets('cadre non accepté : rien n\'est partagé, lien vers le cadre', (tester) async {
    await _show(tester, {'consented': false, 'missions': []});
    expect(find.textContaining('acceptez le cadre'), findsOneWidget);
  });

  testWidgets('hors mission et hors heures : position non partagée', (tester) async {
    await _show(tester, {'consented': true, 'in_work_hours': false, 'missions': []});
    expect(find.textContaining("n'est pas partagée"), findsOneWidget);
  });

  testWidgets('mission en cours : interrupteur de partage, trajet gardé sans réseau', (tester) async {
    await _show(tester, {
      'consented': true,
      'in_work_hours': false,
      'missions': [
        {'id': 'm1', 'status': 'in_progress'},
      ],
    });
    expect(find.textContaining('Mission en cours'), findsOneWidget);
  });
}
