// Aperçus réels des écrans (téléphone, tablette, sombre) avec les polices de la charte.
// À lancer à la main : flutter test test_apercu --update-goldens ; images dans test_apercu/png.
import 'dart:convert';
import 'dart:io';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/assistant_screen.dart';
import 'package:corabeille/screens/field_space.dart';
import 'package:corabeille/screens/guide_screen.dart';
import 'package:corabeille/screens/welcome_screen.dart';
import 'package:corabeille/ui/hive_art.dart';
import 'package:go_router/go_router.dart';
import 'package:corabeille/screens/producer_space.dart';
import 'package:corabeille/screens/staff_settings.dart';
import 'package:corabeille/theme.dart';
import 'package:corabeille/ui/common.dart';
import 'package:corabeille/ui/frame.dart';
import 'package:corabeille/core/display.dart';
import 'package:corabeille/screens/staff_space.dart';
import 'package:corabeille/screens/staff_orders.dart';
import 'package:corabeille/screens/staff_stock.dart';
import 'package:corabeille/screens/me_screen.dart';
import 'package:corabeille/screens/display_screen.dart';
import 'package:corabeille/screens/notifications_settings_screen.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../test/fakes.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

http.Response _ok(Object? d) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': d}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

final _data = <String, Object?>{
  'ordersList': {
    'items': [
      for (var i = 1; i <= 8; i++)
        {
          'id': 'o$i',
          'order_number': 'CMD-00${40 + i}',
          'customer_name': ['Awa Dossou', 'Koffi Agbo', 'Afi Houngbo', 'Sena Kpadé'][i % 4],
          'status': ['confirmed', 'preparing', 'shipped', 'received'][i % 4],
          'payment_verified': i % 3 != 0,
          'created_at': '2026-12-0${i}T09:00:00Z',
          'total_xof': 5000 * i,
        },
    ],
    'total': 8,
    'has_more': false,
    'to_refund': 0,
  },
  'staffStockOverview': [
    for (var i = 1; i <= 8; i++)
      {'id': 'p$i', 'name': ['Miel de karité 500 g', 'Cire d\'abeille', 'Pollen 250 g', 'Propolis'][i % 4], 'sku': 'CB-0$i', 'stock': i * 3, 'threshold': 5, 'published': true, 'tracked': i.isEven},
  ],
  'dashboardTodo': [
    {'key': 'orders_to_prepare', 'path': '/admin/preparation', 'count': 8},
    {'key': 'low_stock', 'path': '/admin/boutique', 'count': 2},
    {'key': 'contacts_new', 'path': '/admin/contacts', 'count': 1},
    {'key': 'mandates_ending', 'path': '/admin/equipe', 'count': 4},
    {'key': 'blog_drafts', 'path': '/admin/blog', 'count': 0},
  ],
  'myTasks': [
    {'id': 't1', 'title': 'Inventaire du dépôt de Cotonou', 'priority': 'high', 'status': 'open', 'due_date': '2026-12-12'},
    {'id': 't2', 'title': 'Valider les étiquettes du miel de karité', 'priority': 'normal', 'status': 'open'},
  ],
  'dashboardPulse': {
    'sales': {'revenue': {'value': 412500}, 'paid_orders': {'value': 23}},
    'orders': {'to_handle': {'value': 8}},
    'refunds': {'to_review': {'value': 1}},
    'delivery': {'active': {'value': 5}},
    'field': {'open_missions': {'value': 6}, 'open_alerts': {'value': 2}},
    'contacts': {'new_contacts': {'value': 12}},
  },
  'notificationPrefs': {'sound': true, 'muted': ['annonces']},
  'fieldHome': {
    'is_agent': true,
    'consented': true,
    'mode': 'off',
    'in_work_hours': true,
    'sos_phone': '+22969927070',
    'missions': [
      {'id': 'm1', 'title': 'Visite du rucher d\'Allada', 'status': 'planned', 'site_label': 'Allada, Atlantique', 'description': 'Contrôle des hausses et relevé du poids.'},
      {'id': 'm2', 'title': 'Récolte Zè', 'status': 'done'},
    ],
    'alerts': [],
    'messages': [
      {'id': 1, 'mine': false, 'body': 'Bonjour, la hausse 3 est à surveiller.', 'created_at': '2026-12-10T08:00:00Z'},
      {'id': 2, 'mine': true, 'body': 'Bien reçu, j\'y vais à 10 h.', 'created_at': '2026-12-10T08:05:00Z'},
    ],
  },
  'appGuideStatus': {'available': true, 'role': 'member', 'screens': [{'route': '/commandes', 'label': 'Mes commandes'}]},
  'producerHome': {
    'settings': {'enabled': true, 'commission': {'ruche': 20}, 'statement_days': 7},
    'profile': {'status': 'approved', 'display_name': 'Rucher de Zè'},
    'products': [
      {'product_id': 'p1', 'status': 'approved', 'category': 'ruche', 'stock_location': 'producteur', 'product': {'name': 'Miel de karité 500 g', 'price_xof': 5000, 'stock': 12}},
      {'product_id': 'p2', 'status': 'proposed', 'category': 'ruche', 'stock_location': 'depot', 'proposed_price_xof': 3500, 'product': {'name': 'Cire d\'abeille'}},
    ],
    'pickups': [
      {'id': 'k1', 'status': 'to_prepare', 'created_at': '2026-12-10T07:00:00Z', 'items': [{'name': 'Miel de karité 500 g', 'qty': 6}]},
    ],
    'sales': [],
    'statements': [
      {'id': 's1', 'code': 'REL-2026-48', 'net_xof': 48000, 'status': 'issued', 'issued_at': '2026-12-01T00:00:00Z', 'lines_count': 12},
    ],
    'moves': [],
  },
};

Future<void> _shot(WidgetTester tester, Widget home, String name, {Size size = const Size(412, 915), Brightness b = Brightness.light, String role = 'admin', double frame = 920}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path == '/api/app/v1/moi') {
        return http.Response(jsonEncode({'id': 'u1', 'full_name': 'Corneille', 'role': role}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return _ok(_data[req.url.pathSegments.last] ?? {});
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(b),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => DisplayScope(prefs: _prefs, child: child!),
      home: WideFrame(maxWidth: frame, child: home),
    ),
  ));
  await tester.pumpAndSettle();
  // Images (logo) décodées avant la capture.
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('png/$name.png'));
}

final _prefs = DisplayPrefs();

void main() {
  setUpAll(() async {
    await _font('Open Sans', ['assets/fonts/OpenSans.ttf']);
    await _font('Playfair Display', ['assets/fonts/PlayfairDisplay.ttf']);
    await _font('MaterialIcons', ['/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });

  testWidgets('équipe téléphone', (t) => _shot(t, const StaffSpace(), 'equipe-telephone', size: const Size(412, 1400)));
  testWidgets('équipe ordinateur', (t) => _shot(t, const StaffSpace(), 'equipe-ordinateur', size: const Size(1440, 1000), frame: 1280));
  testWidgets('moi téléphone', (t) => _shot(t, const MeScreen(), 'moi-telephone', size: const Size(412, 1100)));
  testWidgets('accessibilité téléphone', (t) => _shot(t, const DisplayScreen(), 'accessibilite-telephone'));
  testWidgets('accessibilité ordinateur', (t) => _shot(t, const DisplayScreen(), 'accessibilite-ordinateur', size: const Size(1440, 900), frame: 1280));
  testWidgets('notifications téléphone', (t) => _shot(t, NotificationsSettingsScreen(permission: ({bool ask = false}) async => PermissionStatus.granted), 'notifications-telephone', size: const Size(412, 1300)));
  testWidgets('notifications ordinateur', (t) => _shot(t, NotificationsSettingsScreen(permission: ({bool ask = false}) async => PermissionStatus.granted), 'notifications-ordinateur', size: const Size(1440, 900), frame: 1280));
  testWidgets('réglages ordinateur', (t) => _shot(t, const SettingsCenterScreen(), 'reglages-ordinateur', size: const Size(1440, 900), frame: 1280));
  testWidgets('terrain ordinateur', (t) => _shot(t, const FieldSpace(poll: false, locate: false), 'terrain-ordinateur', size: const Size(1440, 1000), frame: 1280));
  testWidgets('commandes ordinateur', (t) => _shot(t, const StaffOrdersScreen(), 'commandes-ordinateur', size: const Size(1440, 900), frame: 1280));
  testWidgets('stock ordinateur', (t) => _shot(t, const StockListScreen(), 'stock-ordinateur', size: const Size(1440, 900), frame: 1280));
  testWidgets('réglages producteurs ordinateur', (t) => _shot(t, const SettingsSectionScreen(sectionKey: 'producteurs', poll: false), 'reglages-producteurs-ordinateur', size: const Size(1440, 1000), frame: 1280));
  testWidgets('terrain téléphone', (t) => _shot(t, const FieldSpace(poll: false, locate: false), 'terrain-telephone'));
  testWidgets('terrain sombre', (t) => _shot(t, const FieldSpace(poll: false, locate: false), 'terrain-sombre', b: Brightness.dark));
  testWidgets('producteur produits tablette', (t) async {
    await _shot(t, const ProducerSpace(poll: false), 'producteur-tablette', size: const Size(1280, 800));
  });
  testWidgets('réglages téléphone', (t) => _shot(t, const SettingsCenterScreen(), 'reglages-telephone'));

  testWidgets('ouverture animée', (t) => _shot(t, IntroAnimation(onDone: () {}), 'ouverture'));
  testWidgets('bienvenue téléphone', (t) async {
    await _shot(t, WelcomeScreen(onDone: () {}, askPermissions: false), 'bienvenue-telephone');
  });
  testWidgets('bienvenue vue 2 tablette', (t) async {
    t.view.physicalSize = const Size(1280, 800) * 2;
    await _shot(t, WelcomeScreen(onDone: () {}, askPermissions: false), 'bienvenue-tablette', size: const Size(1280, 800));
  });
  testWidgets('guide membre', (t) async {
    final r = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const GuideScreen())]);
    await _shotRouter(t, r, 'guide-membre', role: 'member');
  });
  testWidgets('assistante', (t) async {
    final r = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const AssistantScreen())]);
    await _shotRouter(t, r, 'assistante', role: 'member');
  });
}

Future<void> _shotRouter(WidgetTester tester, GoRouter router, String name, {String role = 'member'}) async {
  tester.view.physicalSize = const Size(412, 915) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path == '/api/app/v1/moi') {
        return http.Response(jsonEncode({'id': 'u1', 'role': role}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return _ok(_data[req.url.pathSegments.last] ?? {});
    }),
  );
  await tester.pumpWidget(AppScope(
    api: api,
    auth: FakeAuth(signedIn: true),
    cart: Cart(),
    messages: ServerMessages(),
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    ),
  ));
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('png/$name.png'));
}
