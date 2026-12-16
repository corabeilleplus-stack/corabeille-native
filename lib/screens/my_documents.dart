// Mes documents (centre des documents, 0186) dans l'application : factures, reçus, devis, avoirs,
// relevés, fiches de paie, rapports de paiement, relevés de taxes… Mêmes fonctions que le site :
// myDocuments (documents de la personne seulement) et documentPdfUrl (lien court vers le PDF
// scellé, demandé au moment d'ouvrir, jamais gardé). Le PDF s'ouvre dans le lecteur de l'appareil.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

class MyDocumentsScreen extends StatefulWidget {
  const MyDocumentsScreen({super.key, this.opener});

  /// Ouverture du PDF (remplaçable dans les tests) ; par défaut, le lecteur de l'appareil.
  final Future<void> Function(String url)? opener;
  @override
  State<MyDocumentsScreen> createState() => _MyDocumentsScreenState();
}

class _MyDocumentsScreenState extends State<MyDocumentsScreen> {
  List<Map<String, dynamic>>? _docs;
  Object? _error;
  bool _started = false;
  String? _opening;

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
      final r = jsonList(await AppScope.of(context).api.fn('myDocuments'));
      if (mounted) setState(() => (_docs = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Map<String, dynamic> doc) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _opening = '${doc['id']}');
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('documentPdfUrl', {'id': doc['id']}));
      final url = '${r['url'] ?? ''}';
      if (!url.startsWith('https://')) throw StateError('url');
      final open = widget.opener ?? (u) => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
      await open(url);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('doc_openFailed'))));
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final docs = _docs;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('doc_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : docs == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: docs.isEmpty
                  ? ListView(children: [EmptyState(s.t('doc_none'), icon: Icons.description_outlined)])
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: docs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _tile(context, docs[i]),
                    ),
            ),
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final issued = DateTime.tryParse('${d['issued_at'] ?? ''}');
    final status = '${d['status'] ?? ''}';
    final series = '${d['series'] ?? ''}';
    final busy = _opening == '${d['id']}';
    return Card(
      key: Key('doc-${d['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('${d['number'] ?? ''}', style: Theme.of(context).textTheme.titleSmall)),
                if (d['amount_xof'] != null)
                  Text(fcfa(context, asInt(d['amount_xof'])), style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (s.has('doc_series_$series')) s.t('doc_series_$series'),
                '${d['title'] ?? ''}',
                if (issued != null) dateTime(context, issued, time: false),
                if (s.has('doc_st_$status')) s.t('doc_st_$status'),
              ].where((x) => x.isNotEmpty).join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (d['has_pdf'] == true) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: Key('doc-open-${d['id']}'),
                onPressed: busy ? null : () => _open(d),
                icon: busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.picture_as_pdf_outlined),
                label: Text(s.t('doc_open')),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(s.t('doc_pdfPending'), style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}
