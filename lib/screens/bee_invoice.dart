// Factures des urgences abeilles (14/12/2026, accord du propriétaire pour le module pdf) :
// - équipe, lieu public : numéro réservé (beeAlertInvoicePrepare), PDF fabriqué ici, déposé dans
//   l'espace privé des rapports (beeAlertReportUpload + emplacement signé), puis envoyé à
//   l'adresse officielle (beeAlertInvoiceSend) ; payée avec sa référence (beeAlertInvoicePaid,
//   administrateur) ;
// - équipe, lieu privé : facture et rapport en PDF à partager (WhatsApp, e-mail…) ;
// - payeur d'un lieu privé, lien reçu par message (/urgences/facture/<jeton>) : rapport, facture,
//   paiement Mobile Money (beeAlertInvoicePayPrepare puis beeAlertInvoicePayConfirm, revérifié
//   par le serveur chez pawaPay) et PDF, sans compte.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/bee_report_pdf.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import '../ui/text_prompt.dart';

/// Tests : remplace le partage du PDF.
Future<void> Function(Uint8List bytes, String name)? debugSharePdf;

/// Tests : remplace la fabrication du PDF (polices et logo chargés depuis les ressources).
Future<Uint8List> Function(S s, Map<String, dynamic> data)? debugBuildPdf;

Future<Uint8List> _build(S s, Map<String, dynamic> data) =>
    debugBuildPdf != null ? debugBuildPdf!(s, data) : buildBeeReportPdf(s, data);

Future<void> sharePdf(Uint8List bytes, String name) async {
  if (debugSharePdf != null) return debugSharePdf!(bytes, name);
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, name: name, mimeType: 'application/pdf')],
    fileNameOverrides: [name],
    title: name,
  ));
}

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Données du PDF à partir de la fiche équipe (lieu privé).
Map<String, dynamic> invoiceDataFromDetail(Map<String, dynamic> d) {
  final a = jsonMap(d['alert']);
  return {
    'invoice_number': a['invoice_number'],
    'code': a['code'],
    'amount': a['price_xof'],
    'paid_at': a['paid_at'],
    'payment_reference': a['payment_reference'],
    'payer_name': a['payer_name'],
    'report': a['responder_report'],
    'alert': a,
    'events': d['events'],
  };
}

class BeeInvoiceBlock extends StatefulWidget {
  const BeeInvoiceBlock({super.key, required this.data, required this.onChanged});
  final Map<String, dynamic> data;
  final Future<void> Function() onChanged;
  @override
  State<BeeInvoiceBlock> createState() => _BeeInvoiceBlockState();
}

class _BeeInvoiceBlockState extends State<BeeInvoiceBlock> {
  bool _busy = false;

  Map<String, dynamic> get _a => jsonMap(widget.data['alert']);

  Future<void> _guard(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Lieu public : numéro réservé, PDF, dépôt privé, envoi à l'adresse officielle.
  Future<void> _sendPublic() => _guard(() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final id = '${_a['id']}';
    final prep = jsonMap(await api.fn('beeAlertInvoicePrepare', {'id': id}));
    final alert = jsonMap(prep['alert']);
    final bytes = await _build(s, {...prep, 'report': prep['report'] ?? alert['responder_report']});
    final slot = jsonMap(await api.fn('beeAlertReportUpload', {'id': id, 'size': bytes.length}));
    await api.uploadSigned(
      bucket: '${slot['bucket']}',
      path: '${slot['path']}',
      token: '${slot['token']}',
      bytes: bytes,
      contentType: 'application/pdf',
    );
    final r = jsonMap(await api.fn('beeAlertInvoiceSend', {'id': id, 'path': slot['path']}));
    if (mounted) _snack(context, s.t('bi_sent', {'n': '${r['invoice_number'] ?? ''}', 'e': '${r['email'] ?? ''}'}));
    await widget.onChanged();
  });

  Future<void> _sharePublic() => _guard(() async {
    final s = S.of(context);
    final prep = jsonMap(await AppScope.of(context).api.fn('beeAlertInvoicePrepare', {'id': _a['id']}));
    final alert = jsonMap(prep['alert']);
    final bytes = await _build(s, {...prep, 'report': prep['report'] ?? alert['responder_report']});
    await sharePdf(bytes, '${prep['invoice_number']}.pdf');
    await widget.onChanged();
  });

  Future<void> _sharePrivate() => _guard(() async {
    final s = S.of(context);
    final data = invoiceDataFromDetail(widget.data);
    final bytes = await _build(s, data);
    await sharePdf(bytes, '${data['invoice_number']}.pdf');
  });

  Future<void> _markPaid() async {
    final s = S.of(context);
    final ref = await promptText(context, title: s.t('bi_markPaid'), label: s.t('bm_reference'), keyPrefix: 'bi-paid');
    if (ref == null || ref.trim().length < 2 || !mounted) return;
    await _guard(() async {
      await AppScope.of(context).api.fn('beeAlertInvoicePaid', {'id': _a['id'], 'reference': ref.trim()});
      if (mounted) _snack(context, s.t('bm_saved'));
      await widget.onChanged();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final a = _a;
    if (widget.data['staff'] != true || a['status'] != 'termine' || (asIntOrNull(a['price_xof']) ?? 0) <= 0) {
      return const SizedBox.shrink();
    }
    final number = '${a['invoice_number'] ?? ''}';
    if (a['place_kind'] == 'public') {
      final paid = a['invoice_paid_at'] != null;
      return ListGroup(
        title: s.t('bi_title'),
        children: [
          CompactTile(
            key: const Key('bi-state'),
            icon: paid ? Icons.check_circle_outline : Icons.receipt_long_outlined,
            title: number.isEmpty ? s.t('bi_none') : number,
            subtitle: paid
                ? s.t('bi_paid', {'r': '${a['invoice_reference'] ?? ''}'})
                : a['invoice_sent_at'] != null
                ? s.t('bm_sentOn', {'d': dateTime(context, DateTime.tryParse('${a['invoice_sent_at']}'))})
                : s.t('bi_notSent'),
          ),
          if (!paid)
            CompactTile(
              key: const Key('bi-send'),
              icon: Icons.outgoing_mail,
              title: a['invoice_sent_at'] != null ? s.t('bi_resend') : s.t('bi_send'),
              subtitle: s.t('bi_sendHelp'),
              onTap: _busy ? null : _sendPublic,
            ),
          CompactTile(
            key: const Key('bi-share'),
            icon: Icons.picture_as_pdf_outlined,
            title: s.t('bi_pdf'),
            onTap: _busy ? null : _sharePublic,
          ),
          if (a['invoice_sent_at'] != null && !paid)
            CompactTile(
              key: const Key('bi-mark-paid'),
              icon: Icons.price_check,
              title: s.t('bi_markPaid'),
              onTap: _busy ? null : _markPaid,
            ),
        ],
      );
    }
    if (a['place_kind'] == 'private') {
      return ListGroup(
        title: s.t('bi_title'),
        children: [
          CompactTile(
            key: const Key('bi-state'),
            icon: a['paid_at'] != null ? Icons.check_circle_outline : Icons.receipt_long_outlined,
            title: number.isEmpty ? s.t('bi_privateNone') : number,
            subtitle: a['paid_at'] != null
                ? s.t('bi_paidOn', {'d': dateTime(context, DateTime.tryParse('${a['paid_at']}'))})
                : number.isEmpty
                ? null
                : s.t('bi_waiting'),
          ),
          if (number.isNotEmpty)
            CompactTile(
              key: const Key('bi-share'),
              icon: Icons.picture_as_pdf_outlined,
              title: a['paid_at'] != null ? s.t('bi_receipt') : s.t('bi_pdf'),
              subtitle: s.t('bi_shareHelp'),
              onTap: _busy ? null : _sharePrivate,
            ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}

// ── Payeur d'un lieu privé (lien reçu par SMS ou WhatsApp) ─────────────────────────────────

class BeeInvoiceScreen extends StatefulWidget {
  const BeeInvoiceScreen({super.key, required this.token});
  final String token;
  @override
  State<BeeInvoiceScreen> createState() => _BeeInvoiceScreenState();
}

class _BeeInvoiceScreenState extends State<BeeInvoiceScreen> {
  Map<String, dynamic>? _v;
  bool _gone = false;
  Object? _error;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final r = await AppScope.of(context).api.fn('beeAlertInvoiceView', {'token': widget.token});
      if (!mounted) return;
      setState(() {
        _v = r is Map ? Map<String, dynamic>.from(r) : null;
        _gone = r is! Map;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pay() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      final p = jsonMap(await api.fn('beeAlertInvoicePayPrepare', {'token': widget.token}));
      if (!mounted) return;
      final ok = await payWithMobileMoney(
        context,
        amount: asInt(p['amount']),
        partnerId: '${p['partnerId']}',
        description: 'CORABEILLE ${p['code'] ?? ''}',
        confirm: (dep) async {
          await api.fn('beeAlertInvoicePayConfirm', {'token': widget.token, 'transaction_id': dep});
        },
      );
      if (ok == true && mounted) {
        _snack(context, s.t('bi_thanks'));
        await _load();
      }
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pdf() async {
    final v = _v!;
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final bytes = await _build(s, {
        'invoice_number': v['invoice_number'],
        'code': v['code'],
        'amount': v['amount'],
        'paid_at': v['paid_at'],
        'payment_reference': v['payment_reference'],
        'payer_name': v['payer_name'],
        'report': v['report'],
        'alert': v,
        'events': v['events'],
      });
      await sharePdf(bytes, '${v['invoice_number']}.pdf');
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final v = _v;
    final Widget body;
    if (_error != null) {
      body = Center(child: ErrorState(_error!, onRetry: _load));
    } else if (_gone) {
      body = Center(child: EmptyState(s.t('bi_gone'), icon: Icons.link_off));
    } else if (v == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final paid = v['paid_at'] != null;
      final place = [v['address'], v['district'], v['city']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ');
      body = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ListGroup(
                title: s.t('bi_report'),
                children: [
                  CompactTile(
                    icon: Icons.emergency_outlined,
                    title: '${v['code'] ?? ''} · ${s.t('bm_k_${v['kind'] ?? 'autre'}')}',
                    subtitle: s.t('bi_date', {'d': dateTime(context, DateTime.tryParse('${v['created_at']}'))}),
                  ),
                  CompactTile(icon: Icons.place_outlined, title: place.isEmpty ? '—' : place),
                  if ('${v['report'] ?? ''}'.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.t('bp_beekeeper'), style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text('${v['report']}'),
                      ]),
                    ),
                ],
              ),
              ListGroup(
                title: s.t('bi_invoiceN', {'n': '${v['invoice_number'] ?? ''}'}),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if ('${v['payer_name'] ?? ''}'.isNotEmpty) Text(s.t('bp_payer', {'n': '${v['payer_name']}'})),
                      const SizedBox(height: 6),
                      Text(fcfa(context, asInt(v['amount'])), style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      if (paid)
                        Row(children: [
                          Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(s.t('bi_paidOn', {'d': dateTime(context, DateTime.tryParse('${v['paid_at']}'))}))),
                        ])
                      else ...[
                        Text(s.t('bi_payHelp')),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          key: const Key('bi-pay'),
                          onPressed: _busy ? null : _pay,
                          icon: const Icon(Icons.payments_outlined),
                          label: Text(s.t('bi_pay')),
                        ),
                      ],
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('bi-pdf'),
                        onPressed: _busy ? null : _pdf,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: Text(paid ? s.t('bi_receipt') : s.t('bi_pdf')),
                      ),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('bi_title'))), body: body);
  }
}
