// Réglages de l'équipe : catégories selon le rôle, identité confirmée avant chaque
// enregistrement, rubriques sensibles sur le site pour l'administration seule.
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/screens/staff_settings.dart';
import 'package:corabeille/screens/staff_accounts.dart' show TeamAccountsScreen;
import 'package:corabeille/ui/common.dart';
import 'package:flutter/widgets.dart' show Key, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};
http.Response _ok(Object? data) => http.Response(
  jsonEncode({'ok': true, 'status': 200, 'data': data}),
  200,
  headers: _json,
);

Future<List<(String, Map<String, dynamic>)>> _show(
  WidgetTester tester,
  Widget home, {
  String role = 'admin',
  FakeAuth? auth,
}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <(String, Map<String, dynamic>)>[];
  final api = Api(
    base: 'https://exemple.test',
    client: MockClient((req) async {
      if (req.url.path == '/api/app/v1/moi') {
        return http.Response(
          jsonEncode({
            'id': 'u1',
            'full_name': 'Corneille',
            'role': role,
            'spaces': ['equipe'],
          }),
          200,
          headers: _json,
        );
      }
      final name = req.url.pathSegments.last;
      calls.add((
        name,
        req.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(req.body) as Map<String, dynamic>,
      ));
      switch (name) {
        case 'fieldBoard':
          return _ok({
            'can_edit_settings':
                role == 'admin' || role == 'operations_manager',
            'settings': {
              'work_hours_enabled': true,
              'work_days': [1, 2, 3, 4, 5],
              'work_start': '08:00:00',
              'work_end': '17:00:00',
              'sos_phone': '+22990000000',
              'alert_roles': ['admin', 'operations_manager'],
            },
          });
        case 'moduleStates':
          return _ok([
            {'key': 'directs', 'enabled': true},
            {'key': 'prets', 'enabled': false},
          ]);
        case 'moduleSwitchBoard':
          return _ok({'ready': true, 'log': []});
        case 'fleetBoard':
          return _ok({
            'can_edit_rules': role == 'admin',
            'settings': {
              'enabled': false,
              'origin_label': 'Miellerie',
              'origin_lat': 6.37,
              'origin_lng': 2.39,
              'road_factor': 1.3,
              'offer_radius_km': 8,
              'max_active_jobs': 2,
              'position_fresh_minutes': 10,
              'round_to_xof': 50,
              'code_max_attempts': 5,
            },
            'rates': [
              {
                'vehicle': 'moto',
                'base_xof': 500,
                'per_km_xof': 150,
                'per_kg_xof': 0,
                'min_xof': 700,
                'max_kg': 30,
                'courier_share_percent': 80,
                'active': true,
              },
            ],
          });
        case 'getManagementSettings':
          return _ok({
            'scope': role == 'admin' ? 'admin' : 'shop',
            'can_edit': role == 'admin',
            'can_edit_zones': role == 'admin',
            'settings': {
              'reservation_minutes': 30,
              'default_deposit_percent': null,
              'escrow_refund_days': 7,
              'delivery_own_team': true,
              'delivery_carrier': false,
              'delivery_pickup': false,
              'delivery_fee_mode': 'zone',
              'delivery_fee_paid_at': 'delivery',
              'guest_checkout_enabled': false,
              'guest_max_pending': 2,
              'fiscal_regime': 'undefined',
              'company_name': 'CORABEILLE',
            },
            'zones': [
              {'id': 'z1', 'name': 'Cotonou', 'fee_xof': 1000, 'active': true},
            ],
          });
        case 'producersBoard':
          return _ok({
            'settings': {
              'producers_enabled': true,
              'producer_commission': {'ruche': 15},
              'producer_statement_days': 7,
              'producer_contract_version': 'v1',
            },
          });
        case 'directBoard':
          return _ok({
            'settings': {
              'producer_proof_days': 30,
              'producer_analysis_categories': ['ruche'],
            },
          });
        case 'contactsAutoFeed':
          return _ok({
            'ready': true,
            'enabled': false,
            'can_switch': role == 'admin',
          });
        case 'payMessagesRead':
          return _ok({
            'ready': true,
            'items': [
              {
                'key': 'deposit_completed',
                'title': 'Paiement reçu',
                'body': 'Merci',
                'app': true,
                'sms': false,
                'email': true,
              },
            ],
          });
        case 'referralSettings':
          return _ok({
            'ready': true,
            'referral_enabled': true,
            'referral_claim_days': 14,
            'referral_rewards': {},
          });
        case 'translationSettings':
          return _ok({
            'ready': true,
            'enabled': true,
            'cap': 100000,
            'used': 10,
            'cached': 3,
            'provider_ready': true,
            'can_switch': true,
          });
        case 'liveSettingsGet':
          return _ok({
            'configured': true,
            'can_announce': false,
            'settings': {
              'default_visibility': 'public',
              'replay_default': true,
              'obs_profile': 'standard',
              'retention_days': null,
              'auto_announce': false,
              'announce_channel_ids': [],
            },
            'destinations': [
              {
                'id': 'd1',
                'network': 'youtube',
                'label': 'YouTube CORABEILLE',
                'key_status': 'missing',
                'is_active': true,
              },
            ],
            'channels': [],
          });
        case 'loyaltySettingsGet':
          return _ok({
            'ready': true,
            'can_edit': role == 'admin',
            'enabled': true,
            'vouchers': true,
            'rules': {
              'per_1000': 10,
              'formation_per_1000': 5,
              'levels': [
                {'key': 'bronze', 'name': 'Bronze', 'min': 0, 'multiplier': 1},
                {'key': 'or', 'name': 'Or', 'min': 500, 'multiplier': 1.5},
              ],
              'redeem': {
                'points': 100,
                'voucher_xof': 1000,
                'min_points': 100,
                'voucher_days': 90,
              },
            },
          });
        case 'accountDeletionAdmin':
          return _ok({
            'ready': true,
            'enabled': true,
            'requests': [
              {
                'id': 'r1',
                'email': 'awa@exemple.bj',
                'status': 'requested',
                'requested_at': '2026-12-01T10:00:00Z',
              },
            ],
          });
        case 'aibSettings':
          return _ok({
            'ready': true,
            'aib_enabled': true,
            'fiscal_regime': 'tva',
            'aib_rate_ifu_percent': 1,
            'aib_rate_no_ifu_percent': 5,
          });
        case 'courierPolicyGet':
          return _ok({
            'ready': true,
            'can_edit': role == 'admin',
            'policy': {
              'require_photo': false,
              'shifts_enabled': false,
              'day_start': '06:00:00',
              'day_end': '22:00:00',
            },
          });
      }
      return _ok({'ok': true});
    }),
  );
  await tester.pumpWidget(
    AppScope(
      api: api,
      auth: auth ?? FakeAuth(signedIn: true),
      cart: Cart(),
      messages: ServerMessages(),
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  test('catégories selon le rôle (comme le site)', () {
    expect(settingsFor('shop_manager').map((c) => c.key), [
      'ventes',
      'commandes',
      'livraison',
    ]);
    expect(settingsFor('operations_manager').map((c) => c.key), [
      'livraison',
      'terrain',
    ]);
    expect(settingsFor('member'), isEmpty);
    expect(settingsFor('admin').length, 15);
    expect(siteSettingsPath('securite'), '/admin/reglages?s=securite');
  });

  testWidgets('centre : l\'administrateur voit Producteurs', (tester) async {
    await _show(tester, const SettingsCenterScreen(), role: 'admin');
    expect(find.byKey(const Key('set-cat-producteurs')), findsOneWidget);
  });

  testWidgets('centre : le gestionnaire boutique ne voit que ses catégories', (
    tester,
  ) async {
    await _show(tester, const SettingsCenterScreen(), role: 'shop_manager');
    expect(find.byKey(const Key('set-cat-commandes')), findsOneWidget);
    expect(find.byKey(const Key('set-cat-securite')), findsNothing);
    expect(find.byKey(const Key('set-cat-ia')), findsNothing);
  });

  testWidgets(
    'terrain : rien n\'est envoyé si l\'identité n\'est pas confirmée',
    (tester) async {
      final auth = FakeAuth(signedIn: true)
        ..bioAvailable = true
        ..unlockResults = [false, true];
      final calls = await _show(
        tester,
        const SettingsSectionScreen(sectionKey: 'terrain', poll: false),
        auth: auth,
      );
      await tester.tap(find.byKey(const Key('set-f-day-6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('set-save')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'fieldSaveSettings'), isEmpty);
      expect(
        find.text('Identité non confirmée : rien n\'a été changé.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('set-save')));
      await tester.pumpAndSettle();
      expect(auth.unlockCalls, 2);
      expect(calls.where((c) => c.$1 == 'fieldSaveSettings').single.$2, {
        'work_hours_enabled': true,
        'work_days': [1, 2, 3, 4, 5, 6],
        'work_start': '08:00',
        'work_end': '17:00',
        'sos_phone': '+22990000000',
        'alert_roles': ['admin', 'operations_manager'],
      });
    },
  );

  testWidgets('modules : interrupteur après confirmation', (tester) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'modules', poll: false),
    );
    await tester.tap(find.byKey(const Key('set-mod-prets')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'moduleSetEnabled').single.$2, {
      'key': 'prets',
      'enabled': true,
    });
  });

  testWidgets(
    'comptes et sécurité : écrans natifs, plus aucun bouton vers le site',
    (tester) async {
      await _show(tester, const SettingsSectionScreen(sectionKey: 'securite'));
      expect(find.byType(TeamAccountsScreen), findsOneWidget);
      expect(find.byKey(const Key('set-site')), findsNothing);
    },
  );

  testWidgets('livraison : réglages, règles des livreurs, après confirmation', (
    tester,
  ) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'livraison', poll: false),
    );
    expect(find.textContaining('Moto'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('set-d-offer_radius_km')),
      '12',
    );
    await tester.enterText(find.byKey(const Key('set-d-max_jobs_day')), '15');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(
      calls
          .where((c) => c.$1 == 'fleetSaveSettings')
          .single
          .$2['offer_radius_km'],
      12,
    );
    expect(
      calls.where((c) => c.$1 == 'courierPolicySave').single.$2['max_jobs_day'],
      15,
    );
    expect(calls.where((c) => c.$1 == 'courierRhythmPolicySave').single.$2, {
      'shifts_enabled': false,
      'day_start': '06:00',
      'day_end': '22:00',
      'min_rest_hours': null,
    });
  });

  testWidgets('livraison : lecture seule pour la boutique', (tester) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'livraison', poll: false),
      role: 'shop_manager',
    );
    expect(find.byKey(const Key('set-save')), findsNothing);
    expect(calls.where((c) => c.$1 == 'fleetSaveSettings'), isEmpty);
  });

  testWidgets(
    'ventes : seules les clés de la rubrique, après confirmation ; nouvelle zone',
    (tester) async {
      final calls = await _show(
        tester,
        const SettingsSectionScreen(sectionKey: 'ventes', poll: false),
      );
      expect(find.text('Cotonou'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('set-m-reservation_minutes')),
        '45',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('set-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('id-ok')));
      await tester.pumpAndSettle();
      final body = calls
          .where((c) => c.$1 == 'saveManagementSettings')
          .single
          .$2;
      expect(body['reservation_minutes'], 45);
      expect(body['escrow_refund_days'], 7);
      expect(body.containsKey('company_name'), isFalse);
      expect(body.containsKey('fiscal_regime'), isFalse);
      await tester.tap(find.byKey(const Key('set-z-new')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('set-z-name')),
        'Abomey-Calavi',
      );
      await tester.enterText(find.byKey(const Key('set-z-fee')), '1500');
      await tester.tap(find.byKey(const Key('set-z-ok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('id-ok')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'saveDeliveryZone').single.$2, {
        'name': 'Abomey-Calavi',
        'fee_xof': 1500,
      });
    },
  );

  testWidgets('ventes : boutique en lecture, sans lien du site', (
    tester,
  ) async {
    await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'ventes', poll: false),
      role: 'shop_manager',
    );
    expect(find.byKey(const Key('set-save')), findsNothing);
    expect(find.byKey(const Key('set-z-new')), findsNothing);
    expect(find.byKey(const Key('set-m-site')), findsNothing);
  });

  testWidgets('entreprise : IFU vérifié avant tout envoi', (tester) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'entreprise', poll: false),
    );
    await tester.enterText(find.byKey(const Key('set-m-company_ifu')), '123');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'saveManagementSettings'), isEmpty);
    await tester.enterText(
      find.byKey(const Key('set-m-company_ifu')),
      '1234567890123',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'saveManagementSettings').single.$2;
    expect(body['company_ifu'], '1234567890123');
    expect(body.containsKey('reservation_minutes'), isFalse);
  });

  testWidgets('producteurs : commission bornée, vente directe enregistrée', (
    tester,
  ) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'producteurs', poll: false),
    );
    await tester.enterText(find.byKey(const Key('set-x-com_ruche')), '80');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'producersSaveSettings'), isEmpty);
    await tester.enterText(find.byKey(const Key('set-x-com_ruche')), '20');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    final p = calls.where((c) => c.$1 == 'producersSaveSettings').single.$2;
    expect(p['producer_commission'], {'ruche': 20});
    expect(p['producer_contract_version'], 'v1');
    expect(
      calls
          .where((c) => c.$1 == 'directSettingsSave')
          .single
          .$2['producer_proof_days'],
      30,
    );
  });

  testWidgets(
    'communication : message de paiement modifié après confirmation',
    (tester) async {
      final calls = await _show(
        tester,
        const SettingsSectionScreen(sectionKey: 'communication', poll: false),
      );
      await tester.tap(find.byKey(const Key('set-c-msg-deposit_completed')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('set-c-body')),
        'Merci, votre dépôt est reçu.',
      );
      await tester.tap(find.byKey(const Key('set-c-ok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('id-ok')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'payMessageSave').single.$2, {
        'key': 'deposit_completed',
        'title': 'Paiement reçu',
        'body': 'Merci, votre dépôt est reçu.',
        'app': true,
        'sms': false,
        'email': true,
      });
    },
  );

  testWidgets(
    'directs : réglages enregistrés ; relais sans lien du site hors administration',
    (tester) async {
      final calls = await _show(
        tester,
        const SettingsSectionScreen(sectionKey: 'directs', poll: false),
        role: 'academic_manager',
      );
      expect(find.text('YouTube CORABEILLE'), findsOneWidget);
      expect(find.byKey(const Key('set-l-site')), findsNothing);
      await tester.enterText(find.byKey(const Key('set-x-retention')), '90');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('set-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('id-ok')));
      await tester.pumpAndSettle();
      expect(
        calls
            .where((c) => c.$1 == 'liveSettingsSave')
            .single
            .$2['retention_days'],
        90,
      );
    },
  );

  testWidgets('fidélité : niveaux vérifiés (croissants) avant envoi', (
    tester,
  ) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'ventes', poll: false),
    );
    await tester.tap(find.byKey(const Key('set-sub-fidelite')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('set-y-l_or_min')), '0');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'loyaltySettingsSave'), isEmpty);
    await tester.enterText(find.byKey(const Key('set-y-l_or_min')), '800');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    final body = calls.where((c) => c.$1 == 'loyaltySettingsSave').single.$2;
    expect((body['rules'] as Map)['levels'], [
      {'key': 'bronze', 'name': 'Bronze', 'min': 0, 'multiplier': 1},
      {'key': 'or', 'name': 'Or', 'min': 800, 'multiplier': 1.5},
    ]);
  });

  testWidgets(
    'suppression de compte : annuler une demande après confirmation',
    (tester) async {
      final calls = await _show(
        tester,
        const SettingsSectionScreen(sectionKey: 'ventes', poll: false),
      );
      await tester.tap(find.byKey(const Key('set-sub-suppression')));
      await tester.pumpAndSettle();
      expect(find.text('awa@exemple.bj'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('id-ok')));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.$1 == 'accountDeletionCancel').single.$2, {
        'id': 'r1',
      });
    },
  );

  testWidgets('boutique : pas de suppression de compte ni de TVA', (
    tester,
  ) async {
    await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'ventes', poll: false),
      role: 'shop_manager',
    );
    expect(find.byKey(const Key('set-sub-fidelite')), findsOneWidget);
    expect(find.byKey(const Key('set-sub-suppression')), findsNothing);
  });

  testWidgets('AIB : taux hors limite refusé avant envoi', (tester) async {
    final calls = await _show(
      tester,
      const SettingsSectionScreen(sectionKey: 'entreprise', poll: false),
    );
    await tester.tap(find.byKey(const Key('set-sub-aib')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('set-y-ifu')), '25');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'aibSettingsSave'), isEmpty);
    await tester.enterText(find.byKey(const Key('set-y-ifu')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('set-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-ok')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.$1 == 'aibSettingsSave').single.$2, {
      'aib_rate_ifu_percent': null,
      'aib_rate_no_ifu_percent': 5,
    });
  });
}
