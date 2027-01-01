// Étiquettes d'un lot (parité du 28/12/2026) : numéro, adresse de vérification, articles imprimables, PDF.
import 'package:corabeille/core/label_sheet_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('planche : 24 places, trois par rangée, toutes dans la feuille A4', () {
    final places = [for (var i = 0; i < 24; i++) labelPlace(i)];
    expect(places.toSet(), hasLength(24));
    expect(places[2], (140, 0.5));
    expect(places[3], (0, 37.5));
    expect(places.every((p) => p.$1 + 70 <= 210 && p.$2 + 37 <= 297), isTrue);
  });

  test('numéro découpé comme sur le site, adresse officielle', () {
    expect(formatSerial('cb1234567890a'), 'CB-12345-67890-A');
    expect(verificationUrl('CB1234567890A'), 'https://corabeille.com/v/CB-12345-67890-A');
  });

  test('lot rappelé : aucune étiquette ; sinon en stock ou tout sauf annulé', () {
    final units = [
      {'serial': 'A', 'status': 'in_stock'},
      {'serial': 'B', 'status': 'sold'},
      {'serial': 'C', 'status': 'void'},
    ];
    expect(printableUnits({'status': 'recalled'}, units, onlyInStock: false), isEmpty);
    expect(printableUnits({'status': 'active'}, units, onlyInStock: true).map((u) => u['serial']), ['A']);
    expect(printableUnits({'status': 'active'}, units, onlyInStock: false).map((u) => u['serial']), ['A', 'B']);
  });

  test('PDF : une page par tranche de 24 étiquettes', () async {
    final units = [for (var i = 0; i < 25; i++) {'serial': 'CB${i.toString().padLeft(11, '0')}', 'status': 'in_stock'}];
    final pdf = await buildLabelSheetPdf(
      lot: {'code': 'L-2026-01', 'products': {'name': 'Miel 500 g'}, 'best_before': '2028-06-01'},
      units: units,
      lotLabel: (c) => 'Lot $c',
      bestBeforeLabel: (d) => 'DLUO $d',
      fonts: (pw.Font.helvetica(), pw.Font.helveticaBold()),
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length, 2);
  });
}
