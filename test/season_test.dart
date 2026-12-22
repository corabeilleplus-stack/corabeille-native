// Décor de saison (serveur 0205) : thème lu sans erreur, logo intact entouré du décor, bannière
// fermable ; rien quand le décor automatique est coupé.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:corabeille/core/season.dart';
import 'package:corabeille/ui/season.dart';

void main() {
  const json = {
    'enabled': true,
    'event': {'code': 'noel'},
    'theme': {'accent': '#B3261E', 'motif': 'stars', 'animation': 'sparkle', 'banner_fr': 'Joyeux Noël !', 'banner_en': 'Merry Christmas!'},
  };
  test('thème lu, valeurs inconnues refusées', () {
    final th = SeasonTheme.fromJson(json)!;
    expect(th.glyph, '★');
    expect(th.banner('en'), 'Merry Christmas!');
    expect(SeasonTheme.fromJson({'enabled': false}), isNull);
    expect(SeasonTheme.fromJson({...json, 'theme': {'accent': 'red'}}), isNull);
  });

  testWidgets('logo intact entouré du décor, bannière fermable', (tester) async {
    Season.notifier.value = SeasonTheme.fromJson(json);
    Season.dismissed.clear();
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Column(children: [SeasonLogo(size: 48), SeasonBanner()])),
    ));
    expect(find.byKey(const Key('season-glyph')), findsOneWidget);
    final img = tester.widget<Image>(find.byType(Image));
    expect((img.image as AssetImage).assetName, 'assets/brand/logo.png');
    expect(find.text('Merry Christmas!'), findsOneWidget); // langue de test : anglais
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.byKey(const Key('season-banner')), findsNothing);
    Season.notifier.value = null;
    await tester.pump();
    expect(find.byKey(const Key('season-glyph')), findsNothing);
  });
}
