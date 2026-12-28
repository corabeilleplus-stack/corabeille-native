// Scanner : ce que l'application ouvre pour chaque code lu (QR d'étiquette, colis, liens…).
import 'dart:convert';
import 'dart:ui';

import 'package:corabeille/api.dart';
import 'package:corabeille/core/cart.dart';
import 'package:corabeille/core/messages.dart';
import 'package:corabeille/core/scan_target.dart';
import 'package:corabeille/core/shortcuts.dart';
import 'package:corabeille/screens/verify_screen.dart';
import 'package:corabeille/ui/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations, MaterialApp;

import 'fakes.dart';

// Code calculé avec l'algorithme du site (src/lib/serial.ts).
const serial = 'CB7K3MQ9ZX2PM';

void main() {
  test('code article : même contrôle que le site (saisie humaine tolérée)', () {
    expect(isValidSerial(serial), isTrue);
    expect(isValidSerial('cb-7k3mq-9zx2p-m'), isTrue);
    expect(isValidSerial('CB-7K3MQ-9ZX2P-N'), isFalse);
    expect(formatSerial(serial), 'CB-7K3MQ-9ZX2P-M');
  });

  test('étiquette d\'article et lien /v/ : vérification dans l\'application', () {
    expect(understandScan(serial).value, '/verifier/$serial');
    final t = understandScan('https://corabeille.com/v/CB-7K3MQ-9ZX2P-M');
    expect((t.kind, t.value), (ScanKind.route, '/verifier/$serial'));
  });

  test('étiquette de colis : commande pour les rôles qui gèrent les commandes', () {
    const url = 'https://corabeille.com/admin/commandes?q=CMD-2026-0042';
    final staff = understandScan(url, role: 'shop_manager');
    expect((staff.kind, staff.value), (ScanKind.route, '/equipe/commandes?q=CMD-2026-0042'));
    expect(understandScan(url, role: 'member').kind, ScanKind.staffOnly);
    expect(understandScan(url).kind, ScanKind.staffOnly);
  });

  test('liens CORABEILLE, autres sites, texte', () {
    expect(
      understandScan('https://corabeille.com/directs/11111111-2222-3333-4444-555555555555').value,
      '/direct/11111111-2222-3333-4444-555555555555',
    );
    expect(understandScan('https://corabeille.com/boutique').value, '/boutique');
    final att = understandScan('https://corabeille.com/attestation/ABC123');
    expect((att.kind, att.value), (ScanKind.site, 'https://corabeille.com/attestation/ABC123'));
    expect(understandScan('https://exemple.org/x').kind, ScanKind.external);
    expect(understandScan('javascript:alert(1)').kind, ScanKind.text);
    expect(understandScan('CORABEILLE-PASS-AB12').kind, ScanKind.text);
    // Billet d'événement : contrôle des entrées pour l'équipe, explication pour les autres.
    expect(understandScan('CB-TK-0A1B2C3D4E', role: 'marketing_manager').value, '/equipe/entrees');
    expect(understandScan('CB-TK-0A1B2C3D4E', role: 'member').kind, ScanKind.ticket);
  });

  test('QR lu avec l\'appareil photo du téléphone : le lien ouvre la bonne page', () {
    expect(routeForLink(Uri.parse('https://corabeille.com/v/CB-7K3MQ-9ZX2P-M')), '/verifier/$serial');
    expect(routeForLink(Uri.parse('https://autre.site/v/$serial')), isNull);
    expect(routeForLink(Uri.parse('com.corabeille.app://open/scanner')), '/scanner');
  });

  testWidgets('vérification : produit authentique', (tester) async {
    final api = Api(
      base: 'https://exemple.test',
      client: MockClient((req) async {
        expect(jsonDecode(req.body), {'code': serial});
        return http.Response(
          jsonEncode({
            'ok': true,
            'status': 200,
            'data': {
              'valid': true,
              'serial': serial,
              'status': 'sold',
              'product': {'name': 'Miel de karité'},
              'lot': {'code': 'L-2026-07', 'apiary': 'Rucher de Dassa', 'recalled': false},
              'verification_count': 2,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(AppScope(
      api: api,
      auth: FakeAuth(),
      cart: Cart(),
      messages: ServerMessages(),
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const VerifyScreen(code: serial),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Produit CORABEILLE authentique'), findsOneWidget);
    expect(find.text('Miel de karité'), findsOneWidget);
    expect(find.text('Rucher de Dassa'), findsOneWidget);
  });

  test('liens des pages publiques (28/12/2026)', () {
    expect(understandScan('https://corabeille.com/contact').value, '/contact');
    expect(understandScan('https://corabeille.com/services/pollinisation').value, '/services/pollinisation');
    expect(understandScan('https://corabeille.com/opportunites').value, '/opportunites');
    expect(understandScan('https://corabeille.com/services/../moi').value, isNot('/services/../moi'));
  });
}
