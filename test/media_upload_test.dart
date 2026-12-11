// Envoi de fichiers : photo de mission (emplacement signé, envoi, enregistrement), type refusé.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/ui/mission_photos.dart';
import 'package:corabeille/screens/courier_docs.dart';
import 'package:corabeille/screens/producer_docs.dart';
import 'package:corabeille/screens/my_refunds.dart';
import 'package:corabeille/ui/media_field.dart';
import 'package:corabeille/screens/staff_prep.dart';
import 'package:corabeille/screens/staff_events.dart';
import 'package:material_ui/material_ui.dart' as m show TextEditingController;
import 'package:corabeille/screens/beekeeper_request.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:corabeille/screens/courier_space.dart' show CourierPhotoTile;
import 'package:corabeille/screens/my_diagnostics.dart';
import 'package:corabeille/core/media_upload.dart';
import 'dart:typed_data' show Uint8List;
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp, Scaffold, SingleChildScrollView;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object data) =>
    http.Response(jsonEncode({'ok': true, 'status': 200, 'data': data}), 200, headers: _json);
final uploads = <String>[];
const _id = '11111111-2222-4333-8444-555555555555';

Future<List<(String, Map<String, dynamic>)>> _show(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(900, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (req.method == 'PUT') {
        uploads.add('${req.url.path}|${req.headers['content-type']}|${req.bodyBytes.length}');
        return http.Response('{}', 200, headers: _json);
      }
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      switch (name) {
        case 'courierDocsStatus':
          return _ok({'ready': true, 'pieces': [{'kind': 'permis', 'state': 'expired', 'expires_on': '2026-11-30'}], 'blocked': true});
        case 'courierUploadUrl':
          return _ok({'path': 'u1/permis-1.pdf', 'token': 'jeton', 'uri': 'courier-docs/u1/permis-1.pdf'});
        case 'courierDocRead':
          return _ok({'available': false, 'reason': 'off'});
        case 'producerDocsMine':
          return _ok({
            'ready': true,
            'compliance': {'ok': false, 'contract_ok': false, 'missing': ['ifu', 'identite']},
            'documents': [
              {'id': 'd1', 'kind': 'identite', 'status': 'rejected', 'review_note': 'Floue', 'file': 'x'},
            ],
            'contract_version': 'v2',
            'contract_text': 'Texte du contrat',
          });
        case 'myDiagnostics':
          return _ok([
            {'id': 'g1', 'description': 'Abeilles mortes devant la ruche', 'status': 'report_sent', 'report': 'Traitement varroa conseillé.', 'created_date': '2026-12-01T09:00:00Z'},
          ]);
        case 'diagnosticPhotoUpload':
          return _ok({'path': 'u1/photo-1.jpg', 'token': 'jeton', 'uri': 'diagnostic-photos/u1/photo-1.jpg'});
        case 'courierPhotoSlot':
          return _ok({'path': '$_id/0123456789abcdef.jpg', 'token': 'jeton'});
        case 'directMine':
          return _ok({'ready': true, 'products': [{'product_id': 'miel1', 'status': 'approved'}], 'proofs': [], 'analyses': []});
        case 'directUpload':
          return _ok({'path': '$_id/abcdef0123456789.jpg', 'token': 'jeton', 'bucket': 'producer-proofs'});
        case 'myProfileKind':
          return _ok({'kind': 'membre', 'roles': [], 'beekeeper': null});
        case 'beekeeperProofUpload':
          final k = jsonDecode(req.body)['kind'];
          return _ok({'path': 'u1/$k-1.jpg', 'token': 'jeton', 'uri': 'beekeeper-proofs/u1/$k-1.jpg'});
        case 'evenementsStaffList':
          return _ok([
            {'id': 'ev1', 'titre': 'Fête du miel', 'date_debut': '2026-12-20T10:00:00Z', 'lieu': 'Parakou', 'is_published': false, 'photos': [], 'videos': []},
          ]);
        case 'prepState':
          return _ok({'ready': true, 'items': [], 'issues': [], 'preparation': {'started_at': '2026-12-11T08:00:00Z', 'started_name': 'Awa'}});
        case 'prepPhotoUpload':
          final k = jsonDecode(req.body)['kind'];
          return _ok({'path': '$k/o1/0123456789abcdef0123456789abcdef.jpg', 'token': 'jeton', 'bucket': 'prep-photos'});
        case 'mediaUploadSlot':
          final pur = jsonDecode(req.body)['purpose'];
          return _ok({'path': 'u1/$pur/$_id.jpg', 'token': 'jeton', 'bucket': 'media'});
        case 'mediaUploadUrl':
          return _ok({'file_url': 'https://exemple.test/storage/v1/object/sign/media/${jsonDecode(req.body)['path']}?token=x'});
        case 'myRefunds':
          return _ok({
            'ready': true,
            'orders': [
              {'id': 'o1', 'order_number': 'CMD-7', 'total_xof': 12000, 'refunded': false, 'claim': null, 'can_request': true},
            ],
          });
        case 'refundProofUpload':
          return _ok({'path': 'u1/preuve-1.jpg', 'token': 'jeton', 'uri': 'refund-proofs/u1/preuve-1.jpg'});
        case 'producerDocUpload':
          return _ok({'path': '$_id/abcdef0123456789.pdf', 'token': 'jeton', 'bucket': 'producer-docs'});
        case 'fieldMissionPhotos':
          return _ok({'ready': true, 'photos': []});
        case 'fieldPhotoSlot':
          return _ok({'ready': true, 'bucket': 'mission-photos', 'path': 'u1/0123456789abcdef0123456789abcdef.jpg', 'token': 'jeton'});
      }
      return _ok({'ok': true});
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  tearDown(() => debugPickMedia = null);

  testWidgets('photo de mission : envoyée puis enregistrée sur la mission', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(2000, 1)), 'photo.jpg', 'image/jpeg');
    uploads.clear();
    final calls = await _show(tester, const Scaffold(body: MissionPhotos(missionId: _id, canAdd: true)));
    await tester.tap(find.byKey(const Key('mp-add-$_id')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'fieldPhotoSlot').single.$2, {'type': 'image/jpeg', 'size': 2000});
    expect(uploads.single, contains('/storage/v1/object/upload/sign/mission-photos/u1/0123456789abcdef0123456789abcdef.jpg|image/jpeg|2000'));
    final add = calls.where((c) => c.$1 == 'fieldPhotoAdd').single.$2;
    expect(add['mission_id'], _id);
    expect(add['file'], 'u1/0123456789abcdef0123456789abcdef.jpg');
  });

  testWidgets('type non accepté : rien n\'est envoyé', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList([1, 2, 3]), 'photo.png', 'image/png');
    final calls = await _show(tester, const Scaffold(body: MissionPhotos(missionId: _id, canAdd: true)));
    await tester.tap(find.byKey(const Key('mp-add-$_id')));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.$1 == 'fieldPhotoSlot'), isFalse);
    expect(find.text('Ce type de fichier n\'est pas accepté ici.'), findsOneWidget);
  });

  testWidgets('livreur : permis expiré renouvelé avec un PDF', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(500, 2)), 'permis.pdf', 'application/pdf');
    uploads.clear();
    final calls = await _show(tester, const Scaffold(body: SingleChildScrollView(child: CourierDocsSection())));
    expect(find.text('Expirée · jusqu\'au 2026-11-30'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cd-add-permis')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cd-expires')), '2031-05-01');
    await tester.pump();
    await tester.tap(find.byKey(const Key('cd-submit')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierUploadUrl').single.$2, {'kind': 'permis', 'content_type': 'application/pdf'});
    expect(uploads.single, contains('/upload/sign/courier-docs/u1/permis-1.pdf|application/pdf|500'));
    expect(calls.where((c) => c.$1 == 'courierDocSubmit').single.$2,
        {'kind': 'permis', 'uri': 'courier-docs/u1/permis-1.pdf', 'expires_on': '2031-05-01', 'no_expiry': false});
  });

  testWidgets('producteur : pièce IFU envoyée en PDF, contrat accepté', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(700, 3)), 'ifu.pdf', 'application/pdf');
    uploads.clear();
    final calls = await _show(tester, const Scaffold(body: SingleChildScrollView(child: ProducerDocsSection())));
    expect(find.text('Refusée · Floue'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pd-add-ifu')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pd-expires')), '2027-12-31');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pd-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerDocUpload').single.$2, {'type': 'application/pdf', 'size': 700});
    expect(uploads.single, contains('/upload/sign/producer-docs/$_id/abcdef0123456789.pdf|application/pdf|700'));
    expect(calls.where((c) => c.$1 == 'producerDocAdd').single.$2,
        {'kind': 'ifu', 'file': '$_id/abcdef0123456789.pdf', 'expires_at': '2027-12-31'});
    await tester.tap(find.byKey(const Key('pd-accept')));
    await tester.pumpAndSettle();
    expect(find.text('Texte du contrat'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pd-accept-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producerAcceptContract').single.$2, {'version': 'v2'});
  });

  testWidgets('client : demande de remboursement avec une photo de preuve', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(800, 6)), 'recu.jpg', 'image/jpeg');
    uploads.clear();
    final calls = await _show(tester, const MyRefundsScreen());
    await tester.tap(find.byKey(const Key('mr-ask-o1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('mr-reason')), 'Commande annulée mais débitée.');
    await tester.tap(find.byKey(const Key('mr-proof')));
    await tester.pumpAndSettle();
    expect(uploads.single, contains('/upload/sign/refund-proofs/u1/preuve-1.jpg|image/jpeg|800'));
    await tester.tap(find.byKey(const Key('mr-submit')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'refundSubmit').single.$2, {
      'order_id': 'o1',
      'reason': 'Commande annulée mais débitée.',
      'proofs': ['refund-proofs/u1/preuve-1.jpg'],
    });
    expect(find.text('Demande envoyée : la boutique l\'étudie.'), findsOneWidget);
  });

  testWidgets('diagnostic : rapport lisible, nouvelle demande avec photo', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(600, 8)), 'ruche.jpg', 'image/jpeg');
    uploads.clear();
    final calls = await _show(tester, const MyDiagnosticsScreen());
    expect(find.textContaining('Rapport envoyé'), findsOneWidget);
    await tester.tap(find.byKey(const Key('md-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('md-desc')), 'Couvain irrégulier');
    await tester.tap(find.byKey(const Key('md-photo')));
    await tester.pumpAndSettle();
    expect(uploads.single, contains('/upload/sign/diagnostic-photos/u1/photo-1.jpg|image/jpeg|600'));
    await tester.tap(find.byKey(const Key('md-submit')));
    await tester.pumpAndSettle();
    final sent = calls.where((c) => c.$1 == 'requestDiagnostic').single.$2;
    expect(sent['description'], 'Couvain irrégulier');
    expect(sent['photos'], ['diagnostic-photos/u1/photo-1.jpg']);
    expect(find.text('Demande envoyée : un technicien vous répondra.'), findsOneWidget);
  });

  testWidgets('livreur : photo du profil public envoyée puis proposée', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(400, 9)), 'moi.jpg', 'image/jpeg');
    uploads.clear();
    var changed = 0;
    final calls = await _show(tester, Scaffold(body: CourierPhotoTile(url: '', pending: false, onChanged: () => changed++)));
    await tester.tap(find.byKey(const Key('c-photo')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'courierPhotoSlot').single.$2, {'content_type': 'image/jpeg'});
    expect(uploads.single, contains('/upload/sign/courier-photos/$_id/0123456789abcdef.jpg|image/jpeg|400'));
    expect(calls.where((c) => c.$1 == 'courierProfileSubmit').single.$2, {'photo_path': '$_id/0123456789abcdef.jpg'});
    expect(changed, 1);
  });

  testWidgets('vente directe : photo du produit et étiquette du lot, puis analyse', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(300, 1)), 'p.jpg', 'image/jpeg');
    final calls = await _show(tester, const Scaffold(body: SingleChildScrollView(child: ProducerDirectSection(names: {'miel1': 'Miel de karité'}))));
    expect(find.text('Miel de karité'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dp-proof-miel1')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'directUpload').length, 2);
    expect(calls.where((c) => c.$1 == 'directProofAdd').single.$2, {
      'product_id': 'miel1',
      'photos': ['$_id/abcdef0123456789.jpg'],
      'lot_label': '$_id/abcdef0123456789.jpg',
    });
    await tester.tap(find.byKey(const Key('dp-analysis-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dp-date')), '2026-12-01');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dp-analysis-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'directAnalysisAdd').single.$2,
        {'analysed_at': '2026-12-01', 'result': 'conforme', 'file': '$_id/abcdef0123456789.jpg'});
  });

  testWidgets('j\'ai un rucher : position, photo, document, demande envoyée', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(200, 2)), 'r.jpg', 'image/jpeg');
    debugApiaryPosition = () async => Position(
          latitude: 9.7,
          longitude: 2.6,
          timestamp: DateTime(2026, 12, 10),
          accuracy: 8,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        );
    addTearDown(() => debugApiaryPosition = null);
    final calls = await _show(tester, const BeekeeperRequestScreen());
    await tester.enterText(find.byKey(const Key('bk-hives')), '12');
    await tester.tap(find.byKey(const Key('bk-locate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bk-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bk-doc')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bk-submit')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'beekeeperSubmit').single.$2, {
      'hive_count': 12,
      'lat': 9.7,
      'lng': 2.6,
      'accuracy': 8.0,
      'photos': ['beekeeper-proofs/u1/photo-1.jpg'],
      'documents': ['beekeeper-proofs/u1/document-1.jpg'],
    });
  });

  testWidgets('couverture d\'article : photo envoyée dans « media », lien rempli', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(700, 4)), 'couv.webp', 'image/webp');
    uploads.clear();
    final c = m.TextEditingController();
    addTearDown(c.dispose);
    final calls = await _show(tester, Scaffold(body: MediaUrlField(controller: c, purpose: 'blog', label: 'Couverture')));
    await tester.tap(find.byKey(const Key('media-pick-blog')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls.where((x) => x.$1 == 'mediaUploadSlot').single.$2, {'purpose': 'blog', 'type': 'image/webp', 'size': 700});
    expect(uploads.single, contains('/upload/sign/media/u1/blog/$_id.jpg|image/webp|700'));
    expect(calls.where((x) => x.$1 == 'mediaUploadUrl').single.$2, {'path': 'u1/blog/$_id.jpg'});
    expect(c.text, startsWith('https://exemple.test/storage/v1/object/sign/media/u1/blog/'));
  });

  testWidgets('préparation : problème avec photo, puis colis fermé photographié', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(900, 5)), 'c.jpg', 'image/jpeg');
    final calls = await _show(tester, const Scaffold(body: SingleChildScrollView(child: PrepSection(orderId: 'o1'))));
    expect(find.text('En cours (Awa)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pp-issue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pp-r-abime')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pp-issue-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'prepReportIssue').single.$2,
        {'order_id': 'o1', 'reason': 'abime', 'photo': 'issues/o1/0123456789abcdef0123456789abcdef.jpg'});
    await tester.tap(find.byKey(const Key('pp-finish')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pp-parcels')), '2');
    await tester.pump();
    await tester.tap(find.byKey(const Key('pp-finish-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'prepFinish').single.$2,
        {'order_id': 'o1', 'parcels': 2, 'photo': 'parcels/o1/0123456789abcdef0123456789abcdef.jpg'});
  });

  testWidgets('photos d\'un produit : ajout puis mise en premier', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(300, 6)), 'miel.jpg', 'image/jpeg');
    final calls = await _show(tester, const Scaffold(body: ProductPhotosEditor(productId: 'miel1', images: ['https://exemple.test/a.jpg'])));
    await tester.tap(find.byKey(const Key('prod-photo-add')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final added = 'https://exemple.test/storage/v1/object/sign/media/u1/product/$_id.jpg?token=x';
    expect(calls.where((c) => c.$1 == 'productPhotosSave').single.$2, {'id': 'miel1', 'images': ['https://exemple.test/a.jpg', added]});
    await tester.tap(find.byKey(const Key('prod-photo-menu-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Mettre en premier'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls.where((c) => c.$1 == 'productPhotosSave').last.$2, {'id': 'miel1', 'images': [added, 'https://exemple.test/a.jpg']});
  });

  testWidgets('événement : vidéo ajoutée puis publication', (tester) async {
    debugPickMedia = (_) async => PickedMedia(Uint8List.fromList(List.filled(2000, 7)), 'v.mp4', 'video/mp4');
    final calls = await _show(tester, const StaffEventsScreen());
    expect(find.textContaining('Fête du miel'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ev-ev1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ev-video-add')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls.where((c) => c.$1 == 'mediaUploadSlot').single.$2, {'purpose': 'event', 'type': 'video/mp4', 'size': 2000});
    final save = calls.where((c) => c.$1 == 'evenementSave').single.$2;
    expect(save['id'], 'ev1');
    expect((save['values'] as Map)['videos'], ['https://exemple.test/storage/v1/object/sign/media/u1/event/$_id.jpg?token=x']);
    await tester.tap(find.byKey(const Key('ev-published')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls.where((c) => c.$1 == 'evenementSave').last.$2, {'id': 'ev1', 'values': {'is_published': true}});
  });
}
