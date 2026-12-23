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
  test('accessoire de saison', () {
    final th = SeasonTheme.fromJson({...json, 'theme': {...(json['theme'] as Map), 'accessory': 'santa_hat'}})!;
    expect(th.hatAsset, 'assets/season/santa_hat.png');
    expect(SeasonTheme.fromJson({...json, 'theme': {...(json['theme'] as Map), 'accessory': '../x'}})!.hatAsset, isNull);
  });

  testWidgets('chapeau sur le logo et la bulle', (tester) async {
    Season.notifier.value = SeasonTheme.fromJson({...json, 'theme': {...(json['theme'] as Map), 'accessory': 'santa_hat'}});
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 40),
        SeasonLogo(size: 48),
        SizedBox(height: 40),
        SeasonHatOn(size: 56, child: SizedBox(width: 56, height: 56)),
      ]))),
    ));
    expect(find.byKey(const Key('season-hat')), findsNWidgets(2));
    expect(find.byKey(const Key('season-glyph')), findsNothing);
    Season.notifier.value = null;
    await tester.pump();
    expect(find.byKey(const Key('season-hat')), findsNothing);
  });

  testWidgets('couronne autour du logo et de la photo', (tester) async {
    Season.notifier.value = SeasonTheme.fromJson({...json, 'theme': {...(json['theme'] as Map), 'frame': 'wreath'}});
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 40),
        SeasonLogo(size: 48),
        SizedBox(height: 40),
        SeasonFrame(size: 88, child: SizedBox(width: 88, height: 88)),
      ]))),
    ));
    expect(find.byKey(const Key('season-wreath')), findsNWidgets(2));
    Season.notifier.value = null;
    await tester.pump();
    expect(find.byKey(const Key('season-wreath')), findsNothing);
  });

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
