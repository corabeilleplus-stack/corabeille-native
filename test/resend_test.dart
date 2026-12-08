// « Renvoyer le code » : attente de 60 s, puis renvoi ; un refus du serveur ne dit pas « envoyé ».
import 'dart:ui';

import 'package:corabeille/ui/resend_code.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp, Scaffold, TextButton;

Future<void> pump(WidgetTester t, Future<bool> Function() onResend) => t.pumpWidget(
  MaterialApp(
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(body: ResendCode(onResend: onResend)),
  ),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = const [
      Locale('fr'),
    ];
  });

  testWidgets('bouton bloqué 60 s, puis nouveau code', (tester) async {
    var calls = 0;
    await pump(tester, () async {
      calls++;
      return true;
    });
    expect(find.text('Renvoyer le code dans 60 s'), findsOneWidget);
    final btn = tester.widget<TextButton>(find.byKey(const Key('resend-code')));
    expect(btn.onPressed, isNull);
    await tester.pump(const Duration(seconds: 61));
    await tester.tap(find.text('Renvoyer le code'));
    await tester.pump();
    expect(calls, 1);
    expect(find.textContaining('Nouveau code envoyé'), findsOneWidget);
    expect(find.text('Renvoyer le code dans 60 s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('refus du serveur : pas de « nouveau code envoyé »', (tester) async {
    await pump(tester, () async => false);
    await tester.pump(const Duration(seconds: 61));
    await tester.tap(find.text('Renvoyer le code'));
    await tester.pump();
    expect(find.textContaining('Nouveau code envoyé'), findsNothing);
    expect(find.text('Renvoyer le code'), findsOneWidget);
  });
}
