// Miellerie : ce qui sort d'un contenant sans passer par la boutique, et le rappel d'un lot. Le
// poste retrouve seul tout ce qui vient du lot rappelé et arrête sa vente sur la plateforme.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'miellerie_forms.dart';

/// Rappels, en cours d'abord. Null avec un poste d'avant la version 0.12.0.
Future<List<Map<String, dynamic>>?> loadRecalls() async {
  try {
    final list = (await poste.get('/v1/rappels'))['rappels'];
    return list == null ? null : jsonList(list);
  } on PosteRefused catch (e) {
    if (e.status == 404) return null;
    rethrow;
  }
}

bool isOpenRecall(Map<String, dynamic> r) => r['clos_au'] == null;

/// Rappel en cours : toute l'équipe le voit dès l'accueil.
class RecallNotice extends StatelessWidget {
  const RecallNotice(this.recall, {super.key, required this.onOpen});
  final Map<String, dynamic> recall;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Material(
          color: toneColor(context, Tone.bad),
          borderRadius: BorderRadius.circular(12),
          child: ListTile(
            key: Key('mi-recall-${recall['id']}'),
            leading: const Icon(Icons.campaign_outlined),
            title: Text(S.of(context).t('mi_recallNotice', {'code': '${recall['lot']}'})),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpen,
          ),
        ),
      );
}

class RecallsPage extends StatefulWidget {
  const RecallsPage({super.key});
  @override
  State<RecallsPage> createState() => _RecallsPageState();
}

class _RecallsPageState extends State<RecallsPage> {
  List<Map<String, dynamic>>? _recalls;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final r = await loadRecalls();
      if (mounted) setState(() => _recalls = r ?? const []);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final list = _recalls;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_a_recall'))),
      body: list == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : EmptyState(posteError(context, _error!)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(s.t('mi_recallHelp')),
                if (list.isEmpty) EmptyState(s.t('mi_noRecalls')),
                for (final r in list) _RecallCard(r, onClosed: _load),
              ],
            ),
    );
  }
}

class _RecallCard extends StatelessWidget {
  const _RecallCard(this.recall, {required this.onClosed});
  final Map<String, dynamic> recall;
  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final r = recall;
    final open = isOpenRecall(r);
    // Arrêt de la vente par lot de la plateforme. Un poste d'avant la 0.13.0 ne l'envoie pas.
    List<String> codes(String? sale) => [
          for (final l in jsonList(r['lots']))
            if (l['plateforme'] != null && l['vente'] == sale) '${l['plateforme']}',
        ];
    final sales = [
      (codes('faite'), 'mi_recallStopped', Tone.ok),
      (codes('en_attente'), 'mi_recallWaiting', Tone.warn),
      (codes('refusee'), 'mi_recallSale', Tone.bad),
      (codes(null), 'mi_recallSale', Tone.warn),
    ];
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(s.t('mi_lotCode', {'code': '${r['lot']}'}), style: t.titleMedium)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: toneColor(context, open ? Tone.bad : Tone.ok),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(s.t(open ? 'mi_recallOpen' : 'mi_recallClosed'), style: t.labelSmall),
              ),
            ]),
            const SizedBox(height: 4),
            Text('${r['motif']}'),
            const SizedBox(height: 8),
            Text(s.t('mi_recallCount', {'n': '${r['pots']}', 'stock': '${r['en_stock']}'}), style: t.titleSmall),
            for (final l in jsonList(r['lots']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${l['code']} · ${stageText(s, l)}'),
                subtitle: Text(l['stade'] == 'fini'
                    ? forKind(s, 'mi_jars', isWax(l), {'n': '${l['pots']}'})
                    : '${l['contenant']} · ${s.t('mi_left', {'kg': kilos(context, l['reste_g'])})}'),
              ),
            if (open)
              for (final (lots, text, tone) in sales)
                if (lots.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: toneColor(context, tone), borderRadius: BorderRadius.circular(12)),
                    child: Text(s.t(text, {'codes': lots.join(', ')})),
                  ),
            if (!open)
              Text('${s.t('mi_recallResult', {
                    'found': '${r['retrouves']}',
                    'replaced': '${r['remplaces']}',
                    'destroyed': '${r['detruits']}',
                  })}\n${r['conclusion']}'),
            if (open && poste.role == 'qualite' && poste.pending == null) ...[
              const SizedBox(height: 12),
              FilledButton(
                key: Key('mi-recall-end-${r['id']}'),
                onPressed: () async {
                  final done = await showDialog<bool>(context: context, builder: (_) => _EndDialog(r));
                  if (done == true) onClosed();
                },
                child: Text(s.t('mi_recallEnd')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EndDialog extends StatefulWidget {
  const _EndDialog(this.recall);
  final Map<String, dynamic> recall;
  @override
  State<_EndDialog> createState() => _EndDialogState();
}

class _EndDialogState extends State<_EndDialog> {
  final _found = TextEditingController();
  final _replaced = TextEditingController();
  final _destroyed = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_found, _replaced, _destroyed, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final numbers = [for (final c in [_found, _replaced, _destroyed]) parseFixed(c.text, 0)];
    if (numbers.contains(null) || _note.text.trim().isEmpty) {
      return setState(() => _error = S.of(context).t('mi_fill'));
    }
    setState(() => _busy = true);
    try {
      await poste.act('/v1/rappels/fin', {
        'rappel': widget.recall['id'],
        'retrouves': numbers[0],
        'remplaces': numbers[1],
        'detruits': numbers[2],
        'conclusion': _note.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      setState(() {
        _busy = false;
        _error = posteError(context, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget field(String id, TextEditingController c, {bool number = true}) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            key: Key('mi-end-$id'),
            controller: c,
            keyboardType: number ? TextInputType.number : null,
            maxLength: number ? null : 200,
            onChanged: (_) => poste.touch(),
            decoration: InputDecoration(labelText: s.t('mi_end_$id'), counterText: ''),
          ),
        );
    return AlertDialog(
      title: Text(s.t('mi_recallEnd')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('mi_recallEndHelp', {'n': '${widget.recall['pots']}'})),
            field('found', _found),
            field('replaced', _replaced),
            field('destroyed', _destroyed),
            field('note', _note, number: false),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, key: const Key('mi-dialog-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('mi-end-ok'), onPressed: _busy ? null : _send, child: Text(s.t('mi_save'))),
      ],
    );
  }
}
