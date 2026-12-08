// Espace personnalisé (propriétaire, 08/12/2026 : « qu'une personne connectée ait directement son
// interface, ses pages et ses accès selon son profil, comme sur le site »). En haut du Fil : salut
// par le prénom, raccourcis de la personne (commandes, panier, compte) et ses espaces selon ses
// rôles, chacun avec son accueil dans l'application (équipe, livreur, producteur, terrain).
// À l'ouverture et à la connexion, chacun arrive directement dans son espace (core/profile.dart).
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

/// Accueil de chaque espace dans l'application.
const kNativeSpaces = {
  'livreur': '/livreur',
  'producteur': '/producteur',
  'terrain': '/terrain',
  'equipe': '/equipe',
};

String firstName(String? full) {
  final p = (full ?? '').trim().split(RegExp(r'\s+'));
  return p.isEmpty ? '' : p.first;
}

class MySpaceCard extends StatefulWidget {
  const MySpaceCard({super.key});
  @override
  State<MySpaceCard> createState() => _MySpaceCardState();
}

class _MySpaceCardState extends State<MySpaceCard> {
  Future<Me>? _me;
  bool? _signedIn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    if (_signedIn != scope.auth.signedIn) {
      _signedIn = scope.auth.signedIn;
      _me = _signedIn! ? scope.api.me() : null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: scope.auth,
      builder: (context, _) {
        if (!scope.auth.signedIn) return const SizedBox.shrink();
        _me ??= scope.api.me();
        return FutureBuilder<Me>(
          future: _me,
          builder: (context, snap) {
            final me = snap.data;
            if (me == null) return const SizedBox.shrink();
            final name = firstName(me.fullName);
            final spaces = me.spaces.where((x) => x != 'membre').toList();
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty
                            ? s.t('hello')
                            : s.t('helloName', {'name': name}),
                        style: t.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          // Achats : comptes membres seulement (règle du serveur).
                          if (me.role == 'member') ...[
                            ActionChip(
                              avatar: const Icon(Icons.receipt_long, size: 18),
                              label: Text(s.t('myOrders')),
                              onPressed: () => context.push('/commandes'),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.shopping_cart, size: 18),
                              label: Text(s.t('myCart')),
                              onPressed: () => context.go('/panier'),
                            ),
                          ],
                          ActionChip(
                            avatar: const Icon(Icons.person, size: 18),
                            label: Text(s.t('myAccount')),
                            onPressed: () => context.go('/moi'),
                          ),
                          for (final sp in spaces)
                            ActionChip(
                              key: Key('space-$sp'),
                              backgroundColor: Brand.gold.withValues(
                                alpha: 0.2,
                              ),
                              avatar: Icon(
                                sp == 'livreur'
                                    ? Icons.delivery_dining
                                    : sp == 'equipe'
                                    ? Icons.dashboard_customize
                                    : Icons.workspaces_outline,
                                size: 18,
                              ),
                              label: Text(s.t('space_$sp')),
                              onPressed: () => _openSpace(context, sp),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

Future<void> _openSpace(BuildContext context, String sp) async {
  // Chaque espace a son accueil dans l'application (équipe, livreur, producteur, terrain).
  final route = kNativeSpaces[sp];
  if (route != null) context.push(route);
}
