// Confirmation d'identité avant un changement sensible (propriétaire, 09/12/2026 : « enregistrement
// réel de l'identité pour éviter le piratage »). Sur le téléphone : empreinte, visage ou code de
// l'appareil ; sans verrouillage possible, une confirmation explicite. Le serveur, lui, vérifie la
// session et la sécurité de l'équipe (staffSecurityGuard) et inscrit l'auteur dans l'historique.
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../ui/common.dart';

Future<bool> confirmIdentity(BuildContext context) async {
  final s = S.of(context);
  final auth = AppScope.of(context).auth;
  if (await auth.biometricAvailable()) {
    return auth.unlock(s.t('id_reason'));
  }
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(s.t('id_title')),
      content: Text(s.t('id_noLock')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          key: const Key('id-ok'),
          onPressed: () => Navigator.pop(d, true),
          child: Text(s.t('confirm')),
        ),
      ],
    ),
  );
  return ok == true;
}
