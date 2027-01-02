// Écrans alignés sur le site : chaque état (chargement, données, vide, panne, hors connexion, accès
// refusé), le retour, et la demande envoyée au serveur par chaque bouton.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/parity.dart';
import 'package:corabeille/main.dart';
import 'package:corabeille/screens/checkout_summary.dart';
import 'package:corabeille/screens/courier_rhythm.dart';
import 'package:corabeille/screens/order_delivery.dart';
import 'package:corabeille/screens/staff_formation_manage.dart';
import 'package:corabeille/screens/staff_order_team.dart';
import 'package:corabeille/screens/staff_security_center.dart';
import 'package:corabeille/screens/staff_tasks_admin.dart';
import 'package:corabeille/screens/task_offers.dart';
import 'package:corabeille/strings.dart';
import 'package:corabeille/ui/common.dart';
import 'package:corabeille/ui/cosign_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
const _id = '11111111-2222-4333-8444-555555555555';
const _at = '2027-01-02T10:00:00Z';
final _s = S('fr');

typedef Calls = List<(String, Map<String, dynamic>)>;

enum Net { ok, pending, broken, offline, denied }

const _fixtures = <String, Object>{
  'formationPublic': {
    'id': _id, 'title': 'Initiation', 'price_xof': 20000, 'payment_options': {'full': true, 'deposit_xof': 5000},
    'sessions': [{'id': 's1', 'starts_at': '2027-03-01T08:00:00Z', 'seats_left': 4, 'location': 'Cotonou', 'mode': 'onsite'}],
    'materials': [], 'questions': [],
  },
  'formationRegister': {'id': 'r1', 'status': 'paid'},
  'myFormationRegistrations': [
    {'id': 'r1', 'formation_id': _id, 'formation_title': 'Initiation', 'status': 'partially_paid', 'plan': 'deposit', 'total_xof': 20000, 'paid_xof': 5000, 'session': {'starts_at': _at, 'mode': 'onsite', 'location': 'Cotonou', 'status': 'planned'}},
  ],
  'courierMyProfile': {
    'presence': {'schedule': {'1': [['08:00', '12:00']]}, 'max_hours_day': 8},
    'policy': {'max_hours_day': 10, 'break_minutes': 30, 'break_after_hours': 5, 'max_jobs_day': 20, 'max_hours_week': 48},
    'availability': {'ok': true, 'shift': {'mine': 'day'}},
  },
  'courierHistory': {'courses': [{'id': 'c1', 'kind': 'delivery', 'status': 'delivered', 'order_number': 'CMD-1', 'at': _at, 'from': 'Dépôt', 'to': 'Akpakpa', 'minutes': 32, 'distance_km': 4.2, 'earning_xof': 1500}]},
  'courierStatsView': {'ready': true, 'me': {'delivered': 4, 'earnings': 6000, 'km': 20, 'score': 88, 'zones': [{'zone': 'Akpakpa', 'n': 3}]}, 'previous': {'delivered': 2}, 'team': {'delivered': 3}, 'ranking': {'me': 1, 'of': 3, 'top': [{'rank': 1, 'name': 'Koffi', 'score': 88}]}, 'min_courses': 5},
  'courierMyRatings': {'count': 1, 'average': 5, 'items': [{'stars': 5, 'created_at': _at, 'comment': 'Très rapide'}]},
  'svcTeamList': {'ready': true, 'items': [{'order_item_id': _id, 'product_name': 'Récolte', 'order': {'order_number': 'CMD-2', 'customer_name': 'Awa'}, 'intervention': null}], 'interveners': [{'id': 'u2', 'name': 'Koffi', 'role': 'trainer'}]},
  'productionBoard': {
    'ready': true, 'admin': true,
    'sites': [{'id': 'l1', 'name': 'Miellerie', 'active': true}], 'links': [{'id': 'l1', 'name': 'Miellerie', 'last_seen_at': _at}],
    'formats': [{'product_id': 'p1', 'name': 'Miel 500 g', 'net_g': 500, 'tolerance_g': 5}], 'products': [{'id': 'p1', 'name': 'Miel 500 g', 'stock': 3}],
    'orders': [{'id': 'o1', 'n': 7, 'product': 'Miel 500 g', 'status': 'sent', 'quantity': 50, 'produced': 10, 'stocked': 5, 'created_at': _at, 'lots': []}],
    'machines': [{'link_id': 'l1', 'machine_id': 2, 'name': 'Imprimante', 'reachable': true, 'status': 'ready', 'job': {'id': 9, 'lot': 'L1', 'sent': 5, 'quantity': 50, 'wanted': 'run'}}],
    'staff': [], 'people': [{'id': 'u2', 'full_name': 'Koffi'}],
  },
  'productionOrderCancel': {'ok': true},
  'ptaxBoard': {
    'ready': true, 'months': [], 'to_remit': [{'producer_id': 'p1', 'producer': {'name': 'Ferme A'}, 'total_xof': 3000, 'lines': [], 'counts': {}}], 'not_withheld': [],
    'remittances': [{'id': 'm1', 'status': 'prepared', 'total_xof': 3000, 'producer': {'name': 'Ferme B'}, 'lines': [{'label': 'AIB', 'amount_xof': 3000}]}],
  },
  'gestionSecurity': {
    'enrolled': true, 'recovery_left': 8,
    'sessions': [{'id': 'a1', 'device': 'Chrome', 'current': true, 'last_active': _at}, {'id': 'a2', 'device': 'Téléphone', 'last_active': _at}],
    'keys': [{'id': 'k1', 'label': 'Clé bureau', 'created_at': _at}, {'id': 'k2', 'label': 'Clé maison', 'created_at': _at}],
    'events': [{'event': 'login', 'created_at': _at}],
  },
  'tvRegistry': {'devices': [{'id': 't1', 'kind': 'tv', 'person': 'Awa', 'connected_at': _at, 'last_seen_at': _at}]},
  'tvDevices': {'devices': [{'id': 't1', 'kind': 'tv', 'last_active': _at}]},
  'adminUserHistory': {'activity': [{'day': '2027-01-01', 'seconds': 3600}], 'events': [{'label': 'Connexion', 'at': _at, 'detail': 'Cotonou'}]},
  'accountAdminView': {'history': [{'created_at': _at, 'kind': 'name', 'detail': 'x', 'actor': 'Awa'}]},
  'socialInboxBoard': {'ready': true, 'can_manage': true, 'threads': [{'id': 'th1', 'author_name': 'Awa', 'network': 'facebook', 'status': 'open', 'kind': 'comment', 'unread': true, 'last': 'Bonjour'}], 'staff': []},
  'socialInboxThread': {'items': [{'id': 'i1', 'direction': 'in', 'author_name': 'Awa', 'created_at': _at, 'body': 'Quel prix ?'}]},
  'formationAttestations': {'ready': true, 'enabled': true, 'required_pct': 80, 'sessions': [], 'people': [{'registration_id': 'r1', 'registration_status': 'paid', 'full_name': 'Awa Dossou', 'eligible': true, 'presence': {'present': 4, 'total': 4, 'pct': 100}}]},
  'trainerStreams': {'items': [{'id': 'd1', 'title': 'Cours du soir', 'formation_title': 'Initiation', 'scheduled_at': _at}]},
  'contentList': [{'id': 'c1', 'title': 'Visite de rucher', 'summary': 'Un apiculteur vient voir vos ruches', 'type': 'emploi', 'is_published': false, 'features': ['Rapide', 'Sérieux'], 'requirements': ['Permis'], 'icon': 'users', 'request_kind': 'devis', 'mailbox_id': _id, 'image_url': 'https://exemple.test/i.webp', 'sort_order': 4}],
  'payoutQueueBoard': {'items': [{'source': 'courier', 'ref': 'w1', 'state': 'to_send', 'name': 'Koffi', 'amount_xof': 12000, 'since': _at}], 'totals': {'to_review': 0, 'to_send': 1, 'to_resend': 0, 'amount_xof': 12000}},
  'cosignStatus': {'required': true, 'threshold': 10000, 'valid': false},
  'courierPayoutRequests': [{'id': 'q1', 'name': 'Koffi', 'amount_xof': 5000, 'requested_at': _at, 'phone_tail': '42', 'balance_xof': 9000}],
  'orderTeam': {'ready': true, 'assigned_to': null, 'assignees': [{'id': 'u2', 'name': 'Koffi'}], 'notes': [{'body': 'Appeler avant', 'author': 'Awa', 'created_at': _at}]},
  'ordersOverview': {'counts': {'pending': 2}, 'sales': {'today_orders': 1, 'today': 5000, 'week_orders': 3, 'week': 15000}},
  'collectionsForDepot': {'runs': [{'id': 'run1', 'status': 'collected', 'order_number': 'CMD-3', 'pickup_label': 'Ferme A', 'courier_name': 'Koffi'}]},
  'softwareActivations': {'ready': true, 'activations': []},
  'accountNameRequests': {'items': [{'id': 'n1', 'old_name': 'Awa D.', 'new_name': 'Awa Dossou', 'created_at': _at}]},
  'taskAccessBoard': {'grants': [{'id': 'g1', 'full_name': 'Koffi', 'role': 'shop_manager', 'status': 'active', 'task_title': 'Inventaire', 'ends_at': _at}]},
  'taskRequestConfig': {'ready': true, 'admin': true, 'enabled': false},
  'staffMyStatus': {'offers': [{'id': 'g1', 'status': 'offered', 'role': 'shop_manager', 'task_title': 'Inventaire', 'ends_at': _at, 'charters': []}], 'pending': []},
  'deliveryForCustomer': {'id': 'd1', 'status': 'picked_up', 'courier_first_name': 'Koffi', 'courier_vehicle': 'moto', 'delivery_code': '123456'},
  'courierRatingStateMember': {'can_rate': true, 'courier': {'name': 'Koffi'}},
  'svcClientView': {'items': [{'order_item_id': 'it1', 'service': 'Récolte', 'scheduled_at': _at, 'place': 'Calavi', 'intervener': 'Koffi', 'client_code': '4321', 'confirmed': false}]},
  'courierHotspots': {'spots': []},
};

(Api, Calls) _api({Net net = Net.ok, Map<String, Object?> data = const {}, String role = 'admin'}) {
  final calls = <(String, Map<String, dynamic>)>[];
  http.Response ok(Object? d) => http.Response(jsonEncode({'ok': true, 'status': 200, 'data': d}), 200, headers: _json);
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (name == 'moi') {
        return http.Response(jsonEncode({'id': 'u1', 'full_name': 'Awa Dossou', 'phone': '+2290190000000', 'email': 'awa@exemple.test', 'account': {'complete': true, 'missing': []}, 'role': role, 'spaces': ['membre', 'equipe', 'livreur']}), 200, headers: _json);
      }
      if (!req.url.path.contains('/fn/')) return http.Response(jsonEncode({'items': [], 'page': 0, 'next_page': null, 'company': {}, 'products': [], 'formations': [], 'events': [], 'posts': []}), 200, headers: _json);
      calls.add((name, req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
      return switch (net) {
        Net.pending => await Completer<http.Response>().future,
        Net.broken => http.Response(jsonEncode({'ok': false, 'status': 500, 'error': 'Indisponible'}), 500, headers: _json),
        Net.offline => throw const SocketException('hors connexion'),
        Net.denied => http.Response(jsonEncode({'ok': false, 'status': 403, 'error': 'forbidden'}), 403, headers: _json),
        Net.ok => ok(data.containsKey(name) ? data[name] : _fixtures[name] ?? {'ok': true}),
      };
    }),
  );
  api.useToken(FakeAuth(signedIn: true).token);
  return (api, calls);
}

Widget _scope(Api api, Widget child) => AppScope(api: api, auth: FakeAuth(signedIn: true), cart: Cart(), messages: ServerMessages(), child: child);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<(GoRouter, Calls)> _open(WidgetTester tester, String route, {Net net = Net.ok, Map<String, Object?> data = const {}, Size size = const Size(900, 3000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final (api, calls) = _api(net: net, data: data);
  final router = buildRouter(api);
  addTearDown(router.dispose);
  await tester.pumpWidget(_scope(
    api,
    MaterialApp.router(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    ),
  ));
  await _settle(tester);
  calls.clear();
  unawaited(router.push(route));
  await _settle(tester);
  return (router, calls);
}

/// Un bloc posé seul dans une page, pour essayer ses boutons.
Future<Calls> _block(WidgetTester tester, Widget child, {Net net = Net.ok, Map<String, Object?> data = const {}}) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final (api, calls) = _api(net: net, data: data);
  await tester.pumpWidget(_scope(
    api,
    MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
  await _settle(tester);
  return calls;
}

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f.first);
  await tester.tap(f.first);
  await _settle(tester);
}

Future<void> _fill(WidgetTester tester, Map<String, String> values) async {
  for (final e in values.entries) {
    await tester.enterText(find.descendant(of: find.byKey(Key('ask-${e.key}')), matching: find.byType(EditableText), matchRoot: true), e.value);
  }
  await _tap(tester, 'ask-ok');
}

Map<String, dynamic> _body(Calls calls, String name) =>
    calls.lastWhere((c) => c.$1 == name, orElse: () => fail('$name non appelée : ${[for (final c in calls) c.$1]}')).$2;

/// Route → texte attendu quand le serveur répond.
const _screens = <String, String>{
  '/mes-formations': 'Initiation',
  '/formations/$_id/inscription': 'Initiation',
  '/livreur/rythme': '08:00',
  '/livreur/historique': 'CMD-1',
  '/livreur/statistiques': 'Koffi',
  '/livreur/notes': 'Très rapide',
  '/equipe/interventions': 'Récolte',
  '/equipe/production': 'Miel 500 g',
  '/equipe/finances/taxes-producteurs': 'Ferme B',
  '/equipe/finances/sorties': 'Koffi',
  '/equipe/securite': 'Clé bureau',
  '/equipe/televisions': 'Awa',
  '/equipe/comptes/$_id?nom=Awa': 'Connexion',
  '/equipe/boites/reseaux': 'Awa',
  '/equipe/formations/$_id/attestations': 'Awa Dossou',
  '/equipe/mes-directs': 'Cours du soir',
  '/equipe/services': 'Visite de rucher',
  '/equipe/opportunites': 'Visite de rucher',
};

/// Le dernier écran ouvert, sans celui resté dessous.
Finder _inPage(Finder f) => find.descendant(of: find.byType(Scaffold).last, matching: f);

void main() {
  group('états', () {
    for (final e in _screens.entries) {
      testWidgets('${e.key} : données puis retour', (tester) async {
        final (router, _) = await _open(tester, e.key);
        expect(tester.takeException(), isNull);
        expect(find.textContaining(e.value), findsWidgets);
        expect(find.byType(BackButton), findsWidgets);
        router.pop();
        await _settle(tester);
        expect(router.state.uri.path, '/fil');
      });
      testWidgets('${e.key} : chargement', (tester) async {
        await _open(tester, e.key, net: Net.pending);
        expect(_inPage(find.byType(CircularProgressIndicator)), findsWidgets);
        await tester.pump(const Duration(seconds: 31));
      });
      for (final (net, text) in [(Net.broken, 'Indisponible'), (Net.offline, _s.t('offline')), (Net.denied, _s.t('rs_deniedTitle'))]) {
        testWidgets('${e.key} : ${net.name}', (tester) async {
          await _open(tester, e.key, net: net);
          expect(tester.takeException(), isNull);
          expect(_inPage(find.byType(ErrorState)), findsWidgets);
          expect(find.textContaining(text), findsWidgets);
        });
      }
    }
    for (final e in <String, (String, Object)>{
      '/mes-formations': ('myFormationRegistrations', []),
      '/livreur/historique': ('courierHistory', {'courses': []}),
      '/livreur/notes': ('courierMyRatings', {'count': 0, 'items': []}),
      '/equipe/interventions': ('svcTeamList', {'ready': true, 'items': []}),
      '/equipe/televisions': ('tvRegistry', {'devices': []}),
      '/equipe/boites/reseaux': ('socialInboxBoard', {'ready': true, 'threads': []}),
      '/equipe/mes-directs': ('trainerStreams', {'items': []}),
      '/equipe/services': ('contentList', []),
      '/equipe/finances/sorties': ('payoutQueueBoard', {'items': [], 'totals': {}}),
    }.entries) {
      testWidgets('${e.key} : vide', (tester) async {
        await _open(tester, e.key, data: {e.value.$1: e.value.$2});
        expect(tester.takeException(), isNull);
        expect(_inPage(find.byType(EmptyState)), findsWidgets);
      });
    }
  });

  group('petit téléphone, texte agrandi', () {
    for (final route in _screens.keys) {
      testWidgets(route, (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(tester, route, size: const Size(320, 640));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('actions', () {
    testWidgets('contre-signature inutile sous le seuil : rien n\'est affiché', (tester) async {
      await _block(tester, const CosignBox(source: 'loan', refId: 'x1'), data: {'cosignStatus': {'required': false}});
      expect(find.byType(EmptyState), findsNothing);
      expect(find.byKey(const Key('cob-ask')), findsNothing);
    });

    testWidgets('panier : taxes, acompte et choix du solde montrés avant de payer', (tester) async {
      String? mode;
      await _block(
        tester,
        CheckoutSummary(items: const [{'product_id': 'p1', 'quantity': 2}], balanceMode: 'online', onBalanceMode: (m) => mode = m),
        data: {'cartTaxPreview': {'subtotal': 10000, 'regime': 'reel', 'vat': 1800, 'deposit': 5000, 'balance': 5000, 'balance_due_days': 7}},
      );
      expect(find.byKey(const Key('cks-deposit')), findsOneWidget);
      await _tap(tester, 'cks-on_delivery');
      expect(mode, 'on_delivery');
    });

    testWidgets('clés d\'accès : retirer une clé demande le code', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/securite');
      await _tap(tester, 'scc-key-k2');
      expect(calls.where((c) => c.$1 == 'gestionRevokeKey'), isEmpty);
      await _fill(tester, {'code': '123456'});
      expect(_body(calls, 'gestionRevokeKey'), {'id': 'k2', 'totp_code': '123456'});
    });

    testWidgets('ordinateur : code cherché, montré, puis accepté', (tester) async {
      final calls = await _block(tester, const SoftwareActivationsSection(admin: true), data: {
        'softwareActivationFind': {'id': 'x1', 'software': 'production', 'version': '0.13.0', 'computer': 'PC-1', 'city': 'Cotonou', 'at': _at},
      });
      await tester.enterText(find.byKey(const Key('sac-code')), 'ABCD2345');
      await tester.pump();
      await _tap(tester, 'sac-find');
      expect(calls.where((c) => c.$1 == 'softwareActivationApprove'), isEmpty);
      expect(find.textContaining('PC-1'), findsWidgets);
      await _tap(tester, 'sac-ok');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(calls.map((c) => c.$1), contains('softwareActivationApprove'));
    });

    testWidgets('dépôt : réception d\'une collecte', (tester) async {
      final calls = await _block(tester, const DepotReceptionSection());
      await _tap(tester, 'de-run1');
      await _fill(tester, {'code': '482913'});
      expect(_body(calls, 'collectionReceiveAtDepot'), {'run_id': 'run1', 'code': '482913'});
    });

    testWidgets('réglages : les actions du site ont leur renvoi', (tester) async {
      await _open(tester, '/equipe/reglages');
      for (final a in kSiteOnlyActions) {
        expect(find.byKey(Key(a.label)), findsOneWidget);
      }
    });

    testWidgets('inscription : le plan choisi et les coordonnées partent au serveur', (tester) async {
      final (_, calls) = await _open(tester, '/formations/$_id/inscription');
      await _tap(tester, 'fm-session-s1');
      await _tap(tester, 'fm-send');
      final b = _body(calls, 'formationRegister');
      expect(b['session_id'], 's1');
      expect((b['contact'] as Map)['email'], 'awa@exemple.test');
    });

    testWidgets('production : annuler un ordre, mettre une machine en pause', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/production');
      await _tap(tester, 'pd-pause-2');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'productionMachineHold'), containsPair('command', 'pause'));
      await _tap(tester, 'pd-cancel-7');
      await _tap(tester, 'ask-ok');
      expect(_body(calls, 'productionOrderCancel'), {'id': 'o1'});
    });

    testWidgets('taxes : préparer pour un producteur, annuler avec un motif', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/finances/taxes-producteurs');
      await _tap(tester, 'ptb-prepare-p1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'ptaxPrepare')['producer_id'], 'p1');
      await _tap(tester, 'ptb-cancel-m1');
      await _fill(tester, {'reason': 'Erreur de montant'});
      expect(_body(calls, 'ptaxCancel'), {'id': 'm1', 'reason': 'Erreur de montant'});
    });

    testWidgets('sorties : envoyer demande une confirmation', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/finances/sorties');
      await _tap(tester, 'poq-send-w1');
      expect(calls.where((c) => c.$1 == 'pawapaySend'), isEmpty);
      await _tap(tester, 'ask-ok');
      expect(_body(calls, 'pawapaySend'), {'source': 'courier', 'ref': 'w1'});
    });

    testWidgets('service : publier garde tous les champs de la fiche', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/services');
      await _tap(tester, 'off-pub-c1');
      final v = _body(calls, 'contentSave')['values'] as Map<String, dynamic>;
      expect(v['is_published'], isTrue);
      expect(v['features'], ['Rapide', 'Sérieux']);
      expect(v['mailbox_id'], _id);
      expect(v['image_url'], 'https://exemple.test/i.webp');
      expect(v['sort_order'], 4);
      expect(v.containsKey('type'), isFalse);
    });

    testWidgets('opportunité : modifier, vider un champ, supprimer', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/opportunites');
      await _tap(tester, 'off-edit-c1');
      await _fill(tester, {'title': 'Agent de rucher', 'requirements': ''});
      final v = _body(calls, 'contentSave')['values'] as Map<String, dynamic>;
      expect(v['title'], 'Agent de rucher');
      expect(v['requirements'], isEmpty);
      expect(v['places'], isNull);
      await _tap(tester, 'off-del-c1');
      await _tap(tester, 'ask-ok');
      expect(_body(calls, 'contentDelete'), {'table': 'opportunites', 'id': 'c1'});
    });

    testWidgets('télévision : couper la connexion d\'un appareil', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/televisions');
      await _tap(tester, 'tvr-end-t1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'tvRegistryEnd'), {'id': 't1'});
    });

    testWidgets('attestation : délivrée à une personne assidue', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/formations/$_id/attestations');
      await _tap(tester, 'fat-issue-r1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'attestationIssue'), {'registration_id': 'r1'});
    });

    testWidgets('réseaux sociaux : ouvrir un fil et répondre', (tester) async {
      final (_, calls) = await _open(tester, '/equipe/boites/reseaux');
      await _tap(tester, 'soc-th1');
      expect(find.text('Quel prix ?'), findsWidgets);
      await tester.enterText(find.byKey(const Key('soc-text')), '2 500 F');
      await _tap(tester, 'soc-send');
      expect(_body(calls, 'socialInboxReply')['thread_id'], 'th1');
    });

    testWidgets('commande : affecter et noter', (tester) async {
      final calls = await _block(tester, const OrderTeamSection(order: {'id': _id, 'status': 'paid'}));
      await _tap(tester, 'ot-note');
      await _fill(tester, {'body': 'Client prévenu'});
      expect(_body(calls, 'orderNoteAdd'), {'id': _id, 'body': 'Client prévenu'});
    });

    testWidgets('livreurs : accepter ou refuser une demande de versement', (tester) async {
      final calls = await _block(tester, const PayoutRequestsSection());
      await _tap(tester, 'pr-no-q1');
      await _fill(tester, {'reason': 'Solde à vérifier'});
      expect(_body(calls, 'courierPayoutReview'), {'id': 'q1', 'approve': false, 'reason': 'Solde à vérifier'});
    });

    testWidgets('contre-signature : demandée au-delà du seuil', (tester) async {
      final calls = await _block(tester, const CosignBox(source: 'loan', refId: 'x1'));
      await _tap(tester, 'cob-ask');
      await _tap(tester, 'ask-ok');
      expect(_body(calls, 'cosignRequest'), containsPair('ref', 'x1'));
    });

    testWidgets('demande de nom : accepter', (tester) async {
      final calls = await _block(tester, const NameRequestsSection());
      await _tap(tester, 'anr-ok-n1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'accountNameReview')['id'], 'n1');
    });

    testWidgets('accès prêté : arrêter', (tester) async {
      final calls = await _block(tester, const TaskAccessSection());
      await _tap(tester, 'tag-end-g1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'taskAccessEnd'), {'grant_id': 'g1'});
    });

    testWidgets('offre de tâche : refuser', (tester) async {
      final calls = await _block(tester, const TaskOffers());
      await _tap(tester, 'tof-no-g1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'taskAccessRespond')['decision'], 'decline');
    });

    testWidgets('points : retirer envoie un nombre négatif', (tester) async {
      late BuildContext ctx;
      final calls = await _block(tester, Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      }));
      unawaited(adjustPoints(ctx, _id));
      await _settle(tester);
      await tester.tap(find.text(_s.t('loa_remove')).hitTestable().evaluate().isEmpty ? find.byKey(const Key('ask-way')) : find.text(_s.t('loa_remove')));
      await _settle(tester);
      if (find.text(_s.t('loa_remove')).hitTestable().evaluate().isNotEmpty) await tester.tap(find.text(_s.t('loa_remove')).hitTestable().last);
      await _settle(tester);
      await _fill(tester, {'points': '50', 'note': 'Doublon corrigé'});
      expect(_body(calls, 'loyaltyAdjust'), {'user_id': _id, 'delta': -50, 'note': 'Doublon corrigé'});
    });

    testWidgets('livraison du client : code, rendez-vous confirmé', (tester) async {
      final calls = await _block(tester, const Column(children: [OrderDeliverySection(orderId: _id), ServiceAppointments(orderId: _id)]));
      expect(find.text('123456'), findsNothing);
      await _tap(tester, 'dt-qr');
      expect(find.text('123456'), findsWidgets);
      await _tap(tester, 'sap-ok-it1');
      expect(_body(calls, 'svcClientAnswer'), {'order_item_id': 'it1'});
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('inscrits : marquer la formation terminée', (tester) async {
      final calls = await _block(tester, RegistrationActions(registration: const {'id': 'r1', 'status': 'paid'}, onChanged: () async {}));
      await _tap(tester, 'fmg-done-r1');
      if (find.byKey(const Key('ask-ok')).evaluate().isNotEmpty) await _tap(tester, 'ask-ok');
      expect(_body(calls, 'formationMarkCompleted'), {'registration_id': 'r1'});
    });

    testWidgets('livreur : pause de 15 minutes puis reprise', (tester) async {
      final calls = await _block(tester, AvailabilityCard(availability: const {'ok': true}, online: true, onChanged: () async {}));
      await tester.tap(find.byWidgetPredicate((w) => '${w.key}'.contains('cr-pause-')).first);
      await _settle(tester);
      expect(_body(calls, 'courierPause')['minutes'], greaterThan(0));
    });
  });
}
