// Signature électronique Didit d'un document (serveur 0245), avant la confirmation habituelle : seulement quand
// l'administrateur l'exige pour ce type de document. La signature se fait dans le module natif Didit (aucune page
// web) avec le jeton créé par le serveur ; le serveur relit ensuite la décision chez Didit.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'identity_check.dart' show identityLauncher;

/// Vrai si la confirmation peut continuer (signature non exigée, déjà faite, ou faite maintenant).
Future<bool> ensureCertifiedSignature(BuildContext context, String type, String subjectId) async {
  final s = S.of(context);
  final api = AppScope.of(context).api;
  final messenger = ScaffoldMessenger.of(context);
  Map<String, dynamic> st;
  try {
    st = jsonMap(await api.fn('signatureStatus', {'type': type, 'subject_id': subjectId}));
  } catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    return false;
  }
  if (st['required'] != true || st['done'] == true) return true;
  if (!context.mounted) return false;
  if (st['open'] != true) {
    messenger.showSnackBar(SnackBar(content: Text(s.t('sig_closed'))));
    return false;
  }
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.t('sig_title')),
      content: Text(st['outdated'] == true
          ? s.t('sig_outdated')
          : s.t('sig_hint', {'level': s.t('sig_level_${st['level']}')})),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('sig-start'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('sig_start'))),
      ],
    ),
  );
  if (go != true || !context.mounted) return false;
  try {
    final r = jsonMap(await api.fn('signatureStart', {
      'type': type,
      'subject_id': subjectId,
      'language': s.lang,
      'platform': 'native',
    }));
    final token = '${r['session_token'] ?? ''}';
    if (token.isEmpty) throw StateError('no_token');
    await identityLauncher(token, s.lang);
    // Le module ne fait que signaler la fin : l'état réel est relu par le serveur chez Didit.
    final after = jsonMap(await api.fn('signatureRefresh', {'request_id': r['request_id']}));
    if (after['status'] == 'signed') {
      messenger.showSnackBar(SnackBar(content: Text(s.t('sig_signed'))));
      return true;
    }
    messenger.showSnackBar(SnackBar(content: Text(s.t(after['status'] == 'declined' ? 'sig_declined' : 'sig_pending'))));
    return false;
  } catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    return false;
  }
}
