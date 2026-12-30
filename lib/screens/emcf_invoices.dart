// Factures normalisées e-MCF dans l'application (30/12/2026), comme le site :
// - client (et équipe autorisée) : factures d'une commande (emcfForOrder) et facture complète
//   (emcfInvoiceDocument), affichée sur le modèle de la DGI ;
// - administrateur : essai des 20 factures de l'auto-déclaration sur le serveur de TEST de la DGI
//   (emcfSelfTestStatus, emcfSelfTestRun), avec le jeton de test du site ; rien n'est écrit dans la base.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/invoice_pdf.dart';
import '../ui/normalized_invoice.dart';
import '../ui/qr_view.dart';

/// Factures normalisées d'une commande (rien d'affiché tant qu'il n'y en a pas).
class OrderInvoicesCard extends StatefulWidget {
  const OrderInvoicesCard({super.key, required this.orderId});
  final String orderId;
  @override
  State<OrderInvoicesCard> createState() => _OrderInvoicesCardState();
}

class _OrderInvoicesCardState extends State<OrderInvoicesCard> {
  List<Map<String, dynamic>> _list = const [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final r = await AppScope.of(context).api.fn('emcfForOrder', {'order_id': widget.orderId});
      if (mounted) setState(() => _list = jsonList(r));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Card(
      key: const Key('order-invoices'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('inv_title'), style: t.titleMedium),
          for (final f in _list) ...[
            const Divider(),
            Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (f['status'] == 'confirmed' && '${f['qr'] ?? ''}'.isNotEmpty) QrView('${f['qr']}', size: 96),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  '${f['type'] == 'FA' || f['type'] == 'EA' ? s.t('inv_credit') : s.t('inv_invoice')} · ${fcfa(context, asIntOrNull(f['amount_xof']) ?? 0)}'
                  '${f['test'] == true ? ' · ${s.t('inv_test')}' : ''}',
                ),
                if (f['status'] == 'confirmed') ...[
                  Text('${f['code'] ?? ''}', style: t.bodySmall),
                  TextButton.icon(
                    key: Key('inv-view-${f['id']}'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => InvoiceDocumentScreen(id: '${f['id']}'),
                    )),
                    icon: const Icon(Icons.description_outlined),
                    label: Text(s.t('inv_view')),
                  ),
                ] else
                  Text(s.t('inv_pending'), style: t.bodySmall),
              ]),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Facture normalisée complète (modèle de la DGI).
class InvoiceDocumentScreen extends StatefulWidget {
  const InvoiceDocumentScreen({super.key, required this.id});
  final String id;
  @override
  State<InvoiceDocumentScreen> createState() => _InvoiceDocumentScreenState();
}

class _InvoiceDocumentScreenState extends State<InvoiceDocumentScreen> {
  Future<Object?>? _future;
  final _page = GlobalKey();
  bool _ready = false;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    _future ??= AppScope.of(context).api.fn('emcfInvoiceDocument', {'id': widget.id}).then((v) {
      if (mounted) setState(() => _ready = jsonMap(v)['invoice'] != null);
      return v;
    });
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('inv_title')),
        actions: [
          IconButton(
            key: const Key('inv-print'),
            tooltip: s.t('inv_print'),
            onPressed: _ready ? () => printInvoices([_page], name: 'Facture-normalisee') : null,
            icon: const Icon(Icons.print_outlined),
          ),
          IconButton(
            key: const Key('inv-share'),
            tooltip: s.t('inv_share'),
            onPressed: _ready ? () => shareInvoices([_page], name: 'Facture-normalisee') : null,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: FutureBuilder<Object?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final d = jsonMap(snap.data);
          if (snap.hasError || d['invoice'] == null) return Center(child: Text(s.t('inv_unavailable')));
          return InteractiveViewer(
            constrained: false,
            minScale: 0.5,
            maxScale: 3,
            child: RepaintBoundary(
              key: _page,
              child: SizedBox(
                width: 760,
                child: NormalizedInvoiceView(seller: jsonMap(d['seller']), invoice: jsonMap(d['invoice'])),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Essai des 20 factures de l'auto-déclaration (administrateur).
class EmcfSelfTestScreen extends StatefulWidget {
  const EmcfSelfTestScreen({super.key});
  @override
  State<EmcfSelfTestScreen> createState() => _EmcfSelfTestScreenState();
}

/// Les 20 cas tels que le serveur les définit (src/lib/emcf-cases.ts) : numéro et titre seulement,
/// le contenu de chaque facture est fixé par le serveur.
const kSelfTestCases = 20;
const kSelfTestCreditOf = {6: 5, 18: 16, 20: 19};

class _EmcfSelfTestScreenState extends State<EmcfSelfTestScreen> {
  Map<String, dynamic>? _status;
  Object? _error;
  bool _started = false;
  bool _running = false;
  final _results = <int, Map<String, dynamic>>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_check());
    }
  }

  Future<void> _check() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('emcfSelfTestStatus', {}));
      if (mounted) setState(() => (_status = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Référence d'un avoir : les 24 caractères du code d'origine, sans tirets.
  static String? reference(String? code) {
    final r = (code ?? '').replaceAll(RegExp(r'[-\s]'), '').toUpperCase();
    return RegExp(r'^[A-Z0-9]{24}$').hasMatch(r) ? r : null;
  }

  Future<void> _runOne(int n) async {
    final api = AppScope.of(context).api;
    setState(() => _results[n] = {'running': true});
    final orig = kSelfTestCreditOf[n];
    final ref = orig == null ? null : reference('${jsonMap(_results[orig]?['security'])['code'] ?? ''}');
    Map<String, dynamic> r;
    try {
      r = jsonMap(await api.fn('emcfSelfTestRun', {'n': n, 'reference': ?ref}));
    } catch (e) {
      r = {'ok': false, 'error': mounted ? errorText(context, e) : '$e'};
    }
    if (mounted) setState(() => _results[n] = r);
  }

  Future<void> _runAll() async {
    setState(() => _running = true);
    for (var n = 1; n <= kSelfTestCases; n++) {
      if (!mounted) return;
      await _runOne(n);
    }
    if (mounted) setState(() => _running = false);
  }

  /// Factures confirmées renvoyées par le serveur, dans l'ordre des cas.
  List<Map<String, dynamic>> get _docs => [for (var n = 1; n <= kSelfTestCases; n++) if (_results[n]?['ok'] == true && _results[n]?['document'] != null) jsonMap(_results[n]!['document'])];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final st = _status;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('est_title'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text(s.t('est_help')),
        const SizedBox(height: 8),
        if (_error != null)
          Text(errorText(context, _error!), style: const TextStyle(color: Color(0xFFB91C1C)))
        else if (st == null)
          const LinearProgressIndicator()
        else if (st['token'] != true)
          Text(s.t('est_noToken'))
        else if (st['ok'] == true)
          Text(
            s.t('est_connected', {
              'ifu': '${st['ifu'] ?? '—'}',
              'nim': '${st['nim'] ?? '—'}',
              'state': '${st['emcf_status'] ?? '—'}',
              'until': '${st['token_valid'] ?? '—'}'.split('T').first,
            }),
            key: const Key('est-connected'),
          )
        else
          Text(s.t('est_notConnected', {'error': '${st['error'] ?? '—'}'})),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (_docs.isNotEmpty)
            OutlinedButton.icon(
              key: const Key('est-print-all'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => InvoicesPreviewScreen(documents: _docs),
              )),
              icon: const Icon(Icons.print_outlined),
              label: Text(s.t('est_printAll', {'n': '${_docs.length}'})),
            ),
          OutlinedButton(onPressed: _check, child: Text(s.t('est_check'))),
          FilledButton(
            key: const Key('est-run-all'),
            onPressed: st?['ok'] == true && !_running ? _runAll : null,
            child: Text(s.t('est_runAll')),
          ),
        ]),
        for (var n = 1; n <= kSelfTestCases; n++)
          if (_results[n] != null)
            Builder(builder: (context) {
              final r = _results[n]!;
              final sec = jsonMap(r['security']);
              return Card(
                child: ListTile(
                  key: Key('est-case-$n'),
                  title: Text(s.t('est_case', {'n': '$n'})),
                  subtitle: Text(
                    r['running'] == true
                        ? s.t('est_running')
                        : r['ok'] == true
                            ? '${sec['code'] ?? ''} · ${sec['counters'] ?? ''} · ${jsonMap(r['amounts'])['total'] ?? ''}'
                            : '${r['error'] ?? ''}',
                  ),
                  trailing: r['running'] == true
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : r['ok'] == true
                          ? const Icon(Icons.check_circle, color: Color(0xFF15803D))
                          : TextButton(onPressed: _running ? null : () => _runOne(n), child: Text(s.t('est_retry'))),
                ),
              );
            }),
      ]),
    );
  }
}

/// Aperçu des factures (une sous l'autre) puis impression ou partage en PDF, une page par facture.
class InvoicesPreviewScreen extends StatefulWidget {
  const InvoicesPreviewScreen({super.key, required this.documents});
  final List<Map<String, dynamic>> documents;
  @override
  State<InvoicesPreviewScreen> createState() => _InvoicesPreviewScreenState();
}

class _InvoicesPreviewScreenState extends State<InvoicesPreviewScreen> {
  late final List<GlobalKey> _keys = [for (final _ in widget.documents) GlobalKey()];
  bool _busy = false;

  Future<void> _go(Future<void> Function(List<GlobalKey>, {required String name}) f) async {
    setState(() => _busy = true);
    try {
      await f(_keys, name: 'Auto-declaration-e-MCF');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('est_printAll', {'n': '${widget.documents.length}'})),
        actions: [
          IconButton(
            key: const Key('est-preview-print'),
            tooltip: s.t('inv_print'),
            onPressed: _busy ? null : () => _go(printInvoices),
            icon: const Icon(Icons.print_outlined),
          ),
          IconButton(
            key: const Key('est-preview-share'),
            tooltip: s.t('inv_share'),
            onPressed: _busy ? null : () => _go(shareInvoices),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      // Toutes les factures sont construites et peintes (pas de liste paresseuse) : chacune peut être
      // photographiée pour sa page du PDF.
      body: InteractiveViewer(
        constrained: false,
        minScale: 0.3,
        maxScale: 3,
        child: SizedBox(
          width: 760,
          child: Column(children: [
            for (var i = 0; i < widget.documents.length; i++) ...[
              RepaintBoundary(
                key: _keys[i],
                child: NormalizedInvoiceView(
                  seller: jsonMap(widget.documents[i]['seller']),
                  invoice: jsonMap(widget.documents[i]['invoice']),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ]),
        ),
      ),
    );
  }
}
