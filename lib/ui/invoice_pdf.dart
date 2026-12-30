// Impression et PDF des factures normalisées dans l'application (30/12/2026, accord du propriétaire pour
// les bibliothèques printing et pdf). La facture affichée (NormalizedInvoiceView) est photographiée à
// haute résolution et posée sur une page A4 par facture : le PDF est exactement ce que l'on voit,
// QR compris, sans deuxième mise en page à tenir à jour.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Image PNG d'une zone peinte (RepaintBoundary) ; null si elle n'est pas encore affichée.
Future<Uint8List?> captureBoundary(GlobalKey key, {double pixelRatio = 2.5}) async {
  final o = key.currentContext?.findRenderObject();
  if (o is! RenderRepaintBoundary) return null;
  final img = await o.toImage(pixelRatio: pixelRatio);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bytes?.buffer.asUint8List();
}

/// Un PDF A4, une facture par page, chaque image ajustée à la largeur de la page.
Future<Uint8List> invoicesPdf(List<Uint8List> pngs, {String title = 'Factures normalisées'}) async {
  final doc = pw.Document(title: title, author: 'CORABEILLE');
  for (final png in pngs) {
    final image = pw.MemoryImage(png);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        build: (_) => pw.FittedBox(fit: pw.BoxFit.contain, alignment: pw.Alignment.topCenter, child: pw.Image(image)),
      ),
    );
  }
  return doc.save();
}

/// Ouvre la feuille d'impression du téléphone (imprimer ou « Enregistrer en PDF »).
Future<void> printInvoices(List<GlobalKey> keys, {required String name}) async {
  final pngs = <Uint8List>[];
  for (final k in keys) {
    final p = await captureBoundary(k);
    if (p != null) pngs.add(p);
  }
  if (pngs.isEmpty) return;
  final bytes = await invoicesPdf(pngs, title: name);
  await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
}

/// Partage le PDF (WhatsApp, e-mail, fichiers…).
Future<void> shareInvoices(List<GlobalKey> keys, {required String name}) async {
  final pngs = <Uint8List>[];
  for (final k in keys) {
    final p = await captureBoundary(k);
    if (p != null) pngs.add(p);
  }
  if (pngs.isEmpty) return;
  await Printing.sharePdf(bytes: await invoicesPdf(pngs, title: name), filename: '$name.pdf');
}
