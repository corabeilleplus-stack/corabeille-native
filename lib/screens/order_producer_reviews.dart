// Avis des clients sur les producteurs d'une commande livrée (14/12/2026, plan unifié lot 3) :
// mêmes fonctions que la page « Mes commandes » du site — producteurs de la commande et avis déjà
// donnés (orderReviewTargets), une note de 1 à 5 avec commentaire facultatif par producteur
// (producerReviewAdd). Le serveur vérifie que la commande est bien celle du client, livrée, et
// que le délai n'est pas passé (open).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';

class OrderProducerReviews extends StatefulWidget {
  const OrderProducerReviews({super.key, required this.orderId});
  final String orderId;
  @override
  State<OrderProducerReviews> createState() => _OrderProducerReviewsState();
}

class _OrderProducerReviewsState extends State<OrderProducerReviews> {
  Map<String, dynamic>? _d;
  final _rating = <String, int>{};
  final _comment = <String, TextEditingController>{};
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    for (final c in _comment.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('orderReviewTargets', {'order_id': widget.orderId}));
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  Future<void> _send(Map<String, dynamic> it) async {
    final s = S.of(context);
    final id = '${it['producer_id']}';
    final text = _comment[id]?.text.trim() ?? '';
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('producerReviewAdd', {
        'order_id': widget.orderId,
        'producer_id': id,
        'rating': _rating[id],
        if (text.isNotEmpty) 'comment': text,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('orv_sent'))));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final items = jsonList(d['items']);
    final open = d['open'] == true;
    if (items.isEmpty || (!open && !items.any((i) => i['review'] != null))) return const SizedBox.shrink();
    const gold = Color(0xFFD4AF37);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('orv_title')),
      if (open && items.any((i) => i['review'] == null)) Text(s.t('orv_help'), style: Theme.of(context).textTheme.bodySmall),
      for (final it in items)
        Card(
          key: Key('orv-${it['producer_id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${it['name'] ?? ''}', style: Theme.of(context).textTheme.titleSmall),
              if (it['review'] != null)
                Row(children: [
                  for (var i = 1; i <= 5; i++) Icon(i <= asInt(jsonMap(it['review'])['rating']) ? Icons.star : Icons.star_border, size: 18, color: gold),
                  const SizedBox(width: 6),
                  Flexible(child: Text(s.t('orv_yours', {'n': '${jsonMap(it['review'])['rating']}'}))),
                ])
              else if (!open)
                Text(s.t('orv_closed'))
              else ...[
                Row(children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      key: Key('orv-star-${it['producer_id']}-$i'),
                      tooltip: s.t('orv_stars', {'n': '$i'}),
                      onPressed: () => setState(() => _rating['${it['producer_id']}'] = i),
                      icon: Icon(i <= (_rating['${it['producer_id']}'] ?? 0) ? Icons.star : Icons.star_border, color: gold),
                    ),
                ]),
                TextField(
                  key: Key('orv-comment-${it['producer_id']}'),
                  controller: _comment.putIfAbsent('${it['producer_id']}', TextEditingController.new),
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(labelText: s.t('orv_comment')),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: Key('orv-send-${it['producer_id']}'),
                    onPressed: _busy || (_rating['${it['producer_id']}'] ?? 0) == 0 ? null : () => _send(it),
                    child: Text(s.t('orv_send')),
                  ),
                ),
              ],
            ]),
          ),
        ),
    ]);
  }
}
