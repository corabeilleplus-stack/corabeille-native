// Choix proposé quand un texte est partagé vers CORABEILLE (core/share_in.dart).
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/voice.dart';
import '../strings.dart';
import 'common.dart';

const kOrderRoles = {'admin', 'shop_manager'};

Future<void> showShareSheet(BuildContext context, String text, {String? role}) {
  final s = S.of(context);
  final router = GoRouter.of(context);
  final short = text.length > 80 ? '${text.substring(0, 80)}…' : text;
  // Une phrase comprise comme commande (« mes commandes », « urgence ») est aussi proposée.
  final intent = understandVoice(text, role: role);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (c) {
      Widget tile(Key key, IconData i, String label, VoidCallback go) => ListTile(
        key: key,
        leading: Icon(i),
        title: Text(label),
        onTap: () {
          Navigator.of(c).pop();
          go();
        },
      );
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(s.t('shareTitle'), style: Theme.of(c).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('« $short »', style: Theme.of(c).textTheme.bodySmall),
          const SizedBox(height: 8),
          tile(
            const Key('share-shop'),
            Icons.search,
            s.t('shareSearchShop'),
            () => router.go(Uri(path: '/boutique', queryParameters: {'q': text}).toString()),
          ),
          if (role != null && kOrderRoles.contains(role))
            tile(
              const Key('share-orders'),
              Icons.receipt_long,
              s.t('shareSearchOrders'),
              () => router.push(
                Uri(path: '/equipe/commandes', queryParameters: {'q': text}).toString(),
              ),
            ),
          tile(
            const Key('share-bees'),
            Icons.emergency,
            s.t('shareBees'),
            () => router.push(
              Uri(path: '/urgence', queryParameters: {'texte': text}).toString(),
            ),
          ),
          if (intent != null && !intent.isSearch)
            tile(
              const Key('share-open'),
              Icons.open_in_new,
              s.t('shareOpenUnderstood'),
              () => router.push(intent.route),
            ),
        ],
      );
    },
  );
}

/// Rôle de la personne connectée, ou null.
Future<String?> currentRole(BuildContext context) async {
  final scope = AppScope.of(context);
  if (!scope.auth.signedIn) return null;
  try {
    return (await scope.api.me()).role;
  } catch (_) {
    return null;
  }
}
