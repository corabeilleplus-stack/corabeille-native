// File unique des sorties d'argent : demandes des livreurs à valider, versements à envoyer ou à renvoyer.
// Interrupteur, plafonds et contre-signature sont vérifiés par le serveur à chaque envoi.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/cosign_box.dart';
import '../ui/remote.dart';
import 'staff_order_team.dart' show PayoutRequestsSection;

class PayoutQueueScreen extends StatelessWidget {
  const PayoutQueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('poq_title'))),
      body: RemotePage<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('payoutQueueBoard')),
        builder: (context, d, reload) {
          final items = jsonList(d['items']);
          final totals = jsonMap(d['totals']);
          String label(String group, Object? v) => s.has('poq_${group}_$v') ? s.t('poq_${group}_$v') : '${v ?? '—'}';
          return [
            if (items.isEmpty)
              EmptyState(s.t('poq_empty'), icon: Icons.outbox_outlined)
            else
              Text(s.t('poq_summary', {
                'v': '${asInt(totals['to_review'])}',
                'e': '${asInt(totals['to_send'])}',
                'r': '${asInt(totals['to_resend'])}',
                'a': fcfa(context, asInt(totals['amount_xof'])),
              })),
            PayoutRequestsSection(onChanged: reload),
            for (final i in items.where((i) => i['state'] != 'to_review'))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${label('src', i['source'])} · ${i['name'] ?? '—'}', style: Theme.of(context).textTheme.titleMedium),
                      Text([
                        label('st', i['state']),
                        if ('${i['label'] ?? ''}'.isNotEmpty) '${i['label']}',
                        if (i['since'] != null) dateTime(context, DateTime.tryParse('${i['since']}')),
                      ].join(' · ')),
                      Text(fcfa(context, asInt(i['amount_xof'])), style: const TextStyle(fontWeight: FontWeight.w600)),
                      if ('${jsonMap(i['transfer'])['failure_message'] ?? ''}'.isNotEmpty)
                        Text(s.t('poq_failure', {'r': '${jsonMap(i['transfer'])['failure_message']}'})),
                      CosignBox(source: '${i['source']}', refId: '${i['ref']}'),
                      ActionButton(
                        key: Key('poq-send-${i['ref']}'),
                        label: s.t('poq_send'),
                        icon: Icons.send_to_mobile_outlined,
                        style: ActionStyle.filled,
                        onPressed: () async {
                          final ok = await askSheet(
                            context,
                            title: s.t('poq_send'),
                            intro: s.t('poq_ask', {'a': fcfa(context, asInt(i['amount_xof'])), 'n': '${i['name'] ?? ''}'}),
                            confirm: s.t('rs_confirm'),
                          );
                          if (ok == null || !context.mounted) return;
                          await runAction(context, (api) => api.fn('pawapaySend', {'source': '${i['source']}', 'ref': '${i['ref']}'}), done: s.t('poq_sent'));
                          await reload();
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ];
        },
      ),
    );
  }
}
