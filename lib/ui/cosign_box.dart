// Contre-signature à côté d'un envoi d'argent : au-delà du seuil, demander la signature d'une autre
// personne, suivre la réponse, retirer la demande. Le serveur revérifie chaque règle.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import 'ask.dart';
import 'common.dart';
import 'remote.dart';

class CosignBox extends StatelessWidget {
  const CosignBox({super.key, required this.source, required this.refId});
  final String source;
  final String refId;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<Map<String, dynamic>>(
      key: ValueKey('cosign-$source-$refId'),
      load: (api) async => jsonMap(await api.fn('cosignStatus', {'source': source, 'ref': refId})),
      isEmpty: (d) => d['required'] != true,
      every: (d) => jsonMap(d['last'])['status'] == 'pending' ? const Duration(seconds: 15) : null,
      builder: (context, d, reload) {
        final last = jsonMap(d['last']);
        final pending = last['status'] == 'pending';
        return [
          Text(s.t('cob_needed', {'a': fcfa(context, asInt(d['threshold']))})),
          if (d['valid'] == true)
            Text(s.t(d['signed_by_me'] == true ? 'cob_byMe' : 'cob_signed'), style: const TextStyle(fontWeight: FontWeight.w600))
          else if (pending) ...[
            Text(s.t('cob_waiting', {'d': dateTime(context, DateTime.tryParse('${last['requested_at'] ?? ''}'))})),
            ActionButton(
              key: const Key('cob-cancel'),
              label: s.t('cob_withdraw'),
              style: ActionStyle.text,
              onPressed: () async {
                if (await runAction(context, (api) => api.fn('cosignCancel', {'id': '${last['id']}'}), done: s.t('rs_done'))) await reload();
              },
            ),
          ] else ...[
            if (last['status'] == 'rejected') Text(s.t('cob_rejected', {'n': '${last['decision_note'] ?? ''}'})),
            ActionButton(
              key: const Key('cob-ask'),
              label: s.t('cob_ask'),
              icon: Icons.draw_outlined,
              onPressed: () async {
                final v = await askSheet(context, title: s.t('cob_ask'), fields: [AskField('note', s.t('cos_noteOptional'), kind: AskKind.lines, required: false, max: 1000)]);
                if (v == null || !context.mounted) return;
                if (await runAction(context, (api) => api.fn('cosignRequest', {'source': source, 'ref': refId, ...v}), done: s.t('cob_asked'))) await reload();
              },
            ),
          ],
        ];
      },
    );
  }
}
