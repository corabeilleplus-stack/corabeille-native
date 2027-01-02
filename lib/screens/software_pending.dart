// Bourse : récoltes et sinistres envoyés à votre nom par un logiciel de terrain, à confirmer ou refuser
// (B-03, serveur 0236, 30/12/2026), comme le site (src/components/field/SoftwarePending.jsx).
// Mêmes fonctions : bourseSoftwarePending, bourseSoftwareDecide. Rien n'est enregistré à votre nom
// tant que vous ne l'avez pas confirmé ; le serveur ne laisse décider que la personne nommée.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

class SoftwarePendingCard extends StatefulWidget {
  const SoftwarePendingCard({super.key});
  @override
  State<SoftwarePendingCard> createState() => _SoftwarePendingCardState();
}

class _SoftwarePendingCardState extends State<SoftwarePendingCard> {
  List<Map<String, dynamic>> _items = const [];
  bool _started = false;
  bool _busy = false;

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
      final d = jsonMap(await AppScope.of(context).api.fn('bourseSoftwarePending', {}));
      if (mounted) setState(() => _items = d['ready'] == true ? jsonList(d['items']) : const []);
    } catch (_) {}
  }

  Future<void> _decide(String id, String decision) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('bourseSoftwareDecide', {'id': id, 'decision': decision}));
      final st = '${r['status'] ?? 'rejected'}';
      messenger.showSnackBar(SnackBar(content: Text(s.t('bsp_done_$st', {'code': '${r['code'] ?? ''}'}))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Card(
      key: const Key('bsp-card'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.l),
        side: const BorderSide(color: Brand.gold, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('bsp_title'), style: t.titleMedium),
            Text(s.t('bsp_help'), style: t.bodySmall),
            for (final it in _items) ...[
              const Divider(),
              Text(
                it['kind'] == 'harvest'
                    ? s.t('bsp_harvest', {'kg': '${it['kg'] ?? '?'}', 'on': '${it['on'] ?? ''}'})
                    : s.t('bsp_claim', {
                        'kind': s.t('bsp_ck_${s.has('bsp_ck_${it['claim_kind']}') ? it['claim_kind'] : 'destruction'}'),
                      }),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if ('${it['description'] ?? ''}'.isNotEmpty) Text('${it['description']}'),
              if ('${it['note'] ?? ''}'.isNotEmpty) Text('${it['note']}', style: t.bodySmall),
              Text(
                s.t('bsp_meta', {
                  'at': dateTime(context, DateTime.tryParse('${it['created_at'] ?? ''}')),
                  'n': '${it['proofs'] ?? 0}',
                }),
                style: t.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  key: Key('bsp-confirm-${it['id']}'),
                  onPressed: _busy ? null : () => _decide('${it['id']}', 'confirm'),
                  icon: const Icon(Icons.check),
                  label: Text(s.t('bsp_confirm')),
                ),
                OutlinedButton.icon(
                  key: Key('bsp-reject-${it['id']}'),
                  onPressed: _busy ? null : () => _decide('${it['id']}', 'reject'),
                  icon: const Icon(Icons.close),
                  label: Text(s.t('bsp_reject')),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
