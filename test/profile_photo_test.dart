// Photo de profil et de couverture : choisie (appareil photo ou galerie), envoyée dans le dossier
// de la personne, puis enregistrée sur le profil (profileUpdate) ; « Retirer » envoie une adresse vide.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/models.dart';
import 'package:corabeille/ui/common.dart';
import 'package:corabeille/ui/profile_header.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold;

import 'fakes.dart';

class _UploadAuth extends FakeAuth {
  _UploadAuth() : super(signedIn: true);
  final uploads = <(int, String, String)>[];
  @override
  Future<String> uploadProfilePhoto(Uint8List bytes, {required String ext, required String contentType}) async {
    uploads.add((bytes.length, ext, contentType));
    return 'https://exemple.supabase.co/storage/v1/object/sign/media/u1/profile/abc.$ext?token=t';
  }
}

void main() {
  Future<(List<Map<String, dynamic>>, _UploadAuth, List<int>)> show(WidgetTester tester, Me me) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final saved = <Map<String, dynamic>>[];
    final refreshed = <int>[];
    final auth = _UploadAuth();
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        if (req.url.pathSegments.last == 'profileUpdate') saved.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'ok': true, 'status': 200, 'data': {}}), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
    await tester.pumpWidget(AppScope(
      api: api,
      auth: auth,
      cart: Cart(),
      messages: ServerMessages(),
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: ProfileHeader(
            me: me,
            onChanged: () => refreshed.add(1),
            picker: (source, {required cover}) async =>
                XFile.fromData(Uint8List.fromList(List.filled(1200, 7)), name: cover ? 'c.jpg' : 'a.png', mimeType: cover ? 'image/jpeg' : 'image/png'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return (saved, auth, refreshed);
  }

  testWidgets('photo de profil prise avec l\'appareil photo', (tester) async {
    final (saved, auth, refreshed) = await show(tester, Me(id: 'u1', fullName: 'Awa Dossou'));
    expect(find.text('AD'), findsOneWidget); // initiales tant qu'il n'y a pas de photo
    await tester.tap(find.byKey(const Key('ph-edit-avatar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ph-remove')), findsNothing);
    await tester.tap(find.byKey(const Key('ph-camera')));
    await tester.pumpAndSettle();
    expect(auth.uploads.single, (1200, 'png', 'image/png'));
    expect(saved.single['avatar_url'], contains('/media/u1/profile/abc.png'));
    expect(refreshed, [1]);
  });

  testWidgets('couverture retirée : adresse vide', (tester) async {
    final (saved, auth, _) = await show(
      tester,
      Me(id: 'u1', fullName: 'Awa', cover: 'https://exemple.supabase.co/x.jpg'),
    );
    await tester.tap(find.byKey(const Key('ph-edit-cover')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ph-remove')));
    await tester.pumpAndSettle();
    expect(saved.single, {'cover_url': ''});
    expect(auth.uploads, isEmpty);
  });
}
