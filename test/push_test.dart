// Notifications de l'application : jeton envoyé au serveur à la connexion, détruit à la
// déconnexion, alerte touchée = bonne page de l'application.
import 'dart:async';
import 'dart:convert';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/push.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

class FakeTransport implements PushTransport {
  FakeTransport({this.available = true});
  final bool available;
  final _reg = StreamController<String>.broadcast();
  final _fg = StreamController<RemoteMessage>.broadcast();
  final _op = StreamController<RemoteMessage>.broadcast();
  RemoteMessage? start;
  String nextToken = 'jeton-telephone-1-xxxxxxxxxxxxxxxx';
  int permissions = 0;
  int unregistered = 0;

  @override
  Future<bool> init() async => available;
  @override
  Future<void> requestPermission() async => permissions++;
  @override
  Future<String?> token() async => nextToken;
  @override
  Stream<String> get tokenRefresh => _reg.stream;
  @override
  Future<void> deleteToken() async => unregistered++;
  @override
  Stream<RemoteMessage> get foreground => _fg.stream;
  @override
  Stream<RemoteMessage> get opened => _op.stream;
  @override
  Future<RemoteMessage?> initial() async => start;
  void refresh(String t) => _reg.add(t);
  void tap(RemoteMessage m) => _op.add(m);
}

Api server(List<Map<String, dynamic>> calls) => Api(
  base: 'https://exemple.test',
  token: () async => 'a.b.c',
  client: MockClient((req) async {
    calls.add({
      'path': req.url.path,
      'body': jsonDecode(req.body.isEmpty ? '{}' : req.body),
    });
    return http.Response(
      jsonEncode({
        'ok': true,
        'data': {'registered': true},
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('adresse du site → page de l\'application, jamais une page web', () {
    expect(routeForServerUrl('/livreur/courses'), '/livreur');
    expect(routeForServerUrl('/membre/commandes/42'), '/commandes');
    expect(routeForServerUrl('/membre'), '/moi');
    expect(routeForServerUrl('/notifications'), '/notifications');
    expect(routeForServerUrl('/urgence-abeilles/suivi?c=1'), '/urgence');
    expect(routeForServerUrl('/boutique?q=miel'), '/boutique');
    expect(routeForServerUrl('https://corabeille.com/directs/1'), '/directs');
    expect(routeForServerUrl('https://autre-site.example/membre'), '/fil');
    expect(routeForServerUrl('/?vue=fil'), '/fil');
    expect(routeForServerUrl(null), '/fil');
    // Notification « Nouvelle version » : mise à jour lancée aussitôt.
    expect(routeForServerUrl('/maj'), '/maj');
    // Appel vidéo : écran d'appel de l'application.
    expect(
      routeForServerUrl('/appel/6f1f5313-b957-4d83-a6c2-31750db2afb8'),
      '/appel/6f1f5313-b957-4d83-a6c2-31750db2afb8',
    );
    expect(routeForServerUrl('/appel/pas-un-id'), '/fil');
  });

  test('connecté : jeton envoyé au serveur ; renouvelé : renvoyé', () async {
    final calls = <Map<String, dynamic>>[];
    final t = FakeTransport();
    final push = PushService(
      api: server(calls),
      auth: FakeAuth(signedIn: true),
      open: (_) {},
      transport: t,
      appVersion: '0.13.0',
      showLocal: false,
    );
    await push.start();
    await settle();
    expect(t.permissions, 1);
    expect(calls, hasLength(1));
    expect(calls.first['path'], '/api/app/v1/fn/pushNativeRegister');
    expect(calls.first['body']['token'], 'jeton-telephone-1-xxxxxxxxxxxxxxxx');
    expect(calls.first['body']['platform'], 'android');
    expect(calls.first['body']['app_version'], '0.13.0');
    // Même jeton : pas de nouvel envoi ; jeton renouvelé : envoyé.
    t.refresh('jeton-telephone-1-xxxxxxxxxxxxxxxx');
    t.refresh('jeton-telephone-2-xxxxxxxxxxxxxxxx');
    await settle();
    expect(calls.map((c) => c['body']['token']), [
      'jeton-telephone-1-xxxxxxxxxxxxxxxx',
      'jeton-telephone-2-xxxxxxxxxxxxxxxx',
    ]);
    push.dispose();
  });

  test('visiteur : rien envoyé ; connexion puis déconnexion', () async {
    final calls = <Map<String, dynamic>>[];
    final auth = FakeAuth();
    final t = FakeTransport();
    final push = PushService(
      api: server(calls),
      auth: auth,
      open: (_) {},
      transport: t,
      showLocal: false,
    );
    await push.start();
    await settle();
    expect(calls, isEmpty);
    expect(t.permissions, 0);

    await auth.signInWithPassword('a@b.c', 'x');
    await settle();
    expect(calls, hasLength(1));
    expect(push.registered, 'jeton-telephone-1-xxxxxxxxxxxxxxxx');

    // Déconnexion : le serveur retire d'abord ce téléphone du compte (session encore valide),
    // puis le jeton est détruit chez Firebase ; plus aucun envoi pour ce compte.
    await auth.signOut();
    await settle();
    expect(calls, hasLength(2));
    expect(calls.last['path'], endsWith('/pushNativeUnregister'));
    expect(calls.last['body'], {'token': 'jeton-telephone-1-xxxxxxxxxxxxxxxx'});
    expect(t.unregistered, 1);
    expect(push.registered, isNull);
    t.refresh('jeton-apres-deconnexion-xxxxxxxxxxx');
    await settle();
    expect(calls, hasLength(2));

    // Autre compte sur le même téléphone : jeton neuf.
    t.nextToken = 'jeton-compte-2-xxxxxxxxxxxxxxxxxxx';
    await auth.signInWithPassword('b@b.c', 'x');
    await settle();
    expect(calls.last['body']['token'], 'jeton-compte-2-xxxxxxxxxxxxxxxxxxx');
    push.dispose();
  });

  test('déconnexion sans réseau : le retrait échoue, la déconnexion se fait quand même', () async {
    final auth = FakeAuth();
    final t = FakeTransport();
    var down = false;
    final api = Api(
      base: 'https://exemple.test',
      token: () async => 'a.b.c',
      client: MockClient((req) async {
        if (down) throw http.ClientException('hors ligne');
        return http.Response(jsonEncode({'ok': true, 'data': {'registered': true}}), 200, headers: {'content-type': 'application/json'});
      }),
    );
    final push = PushService(api: api, auth: auth, open: (_) {}, transport: t, showLocal: false);
    await push.start();
    await auth.signInWithPassword('a@b.c', 'x');
    await settle();
    expect(push.registered, isNotNull);
    down = true;
    await auth.signOut();
    await settle();
    expect(auth.signedIn, isFalse);
    expect(t.unregistered, 1);
    push.dispose();
  });

  test('alerte touchée : la bonne page s\'ouvre (aussi au démarrage)', () async {
    final opened = <String>[];
    final t = FakeTransport()
      ..start = const RemoteMessage(data: {'url': '/livreur'});
    final push = PushService(
      api: server([]),
      auth: FakeAuth(),
      open: opened.add,
      transport: t,
      showLocal: false,
    );
    await push.start();
    t.tap(const RemoteMessage(data: {'url': '/membre/commandes/7'}));
    await settle();
    expect(opened, ['/livreur', '/commandes']);
    push.dispose();
  });

  test('sans configuration Firebase : rien ne se passe, rien ne casse', () async {
    final calls = <Map<String, dynamic>>[];
    final push = PushService(
      api: server(calls),
      auth: FakeAuth(signedIn: true),
      open: (_) {},
      transport: FakeTransport(available: false),
      showLocal: false,
    );
    await push.start();
    await settle();
    expect(calls, isEmpty);
    push.dispose();
  });
}
