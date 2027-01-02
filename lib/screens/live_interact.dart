// Directs interactifs côté spectateur (14/12/2026, plan unifié lot 3 avec les directs des
// producteurs) : mêmes fonctions et mêmes règles que la page du direct sur le site
// (LiveInteract.jsx) — invitation à co-animer ou à intervenir à l'écran (accepter, refuser),
// demande de participation (et son annulation), demande d'accès à un direct privé, producteur en
// cours de présentation avec ses produits, commentaire épinglé, boutons montrés par l'animateur.
// Le serveur décide de tout (liveFeed, liveJoinRequest, liveInvitationRespond).
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/shortcuts.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Lien d'un bouton du direct ou d'un produit : écran de l'application quand il existe.
Future<void> openLiveLink(BuildContext context, String url) async {
  final m = RegExp(r'^/(boutique|formations|evenements|blog)/([^/?#]+)').firstMatch(url);
  if (m != null) {
    const types = {'boutique': 'produits', 'formations': 'formations', 'evenements': 'evenements', 'blog': 'articles'};
    await context.push('/fiche/${types[m[1]]}/${m[2]}');
    return;
  }
  final uri = Uri.tryParse(url.startsWith('/') ? 'https://corabeille.com$url' : url);
  if (uri == null) return;
  final route = routeForLink(uri);
  if (route != null) {
    if (context.mounted) await context.push(route);
    return;
  }
  if (uri.scheme == 'https') await launchUrl(uri, mode: LaunchMode.externalApplication);
}

String _roleText(S s, Object? role) => s.t('li_role_${role ?? 'guest'}');

/// Ma place dans le direct : invitation reçue, participation acceptée, demande en attente, ou
/// bouton pour demander à participer (direct ouvert aux demandes).
class LiveParticipation extends StatefulWidget {
  const LiveParticipation({super.key, required this.id, required this.me, required this.joinMode, required this.signedIn, required this.onChanged});
  final String id;
  final List<Map<String, dynamic>> me;
  final String joinMode;
  final bool signedIn;
  final Future<void> Function() onChanged;
  @override
  State<LiveParticipation> createState() => _LiveParticipationState();
}

class _LiveParticipationState extends State<LiveParticipation> {
  bool _busy = false;

  Future<void> _run(String fn, Map<String, dynamic> args, {String? done}) async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn(fn, args);
      if (done != null && mounted) _snack(context, done);
      await widget.onChanged();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Map<String, dynamic>? find(bool Function(Map<String, dynamic>) t) {
      for (final p in widget.me) {
        if (t(p)) return p;
      }
      return null;
    }

    final invitation = find((p) => p['origin'] == 'invitation' && p['status'] == 'pending');
    final request = find((p) => p['origin'] == 'request' && p['status'] == 'pending' && p['role'] == 'guest');
    final accepted = find((p) => p['status'] == 'accepted' && p['role'] != 'viewer');
    if (invitation != null) {
      return Card(
        key: const Key('li-invitation'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s.t('li_invited', {'r': _roleText(s, invitation['role'])}), style: Theme.of(context).textTheme.titleSmall),
            if ('${invitation['message'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('« ${invitation['message']} »')),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(
                key: const Key('li-accept'),
                onPressed: _busy ? null : () => _run('liveInvitationRespond', {'participant_id': invitation['id'], 'decision': 'accept'}, done: s.t('li_accepted')),
                child: Text(s.t('li_accept')),
              ),
              OutlinedButton(
                key: const Key('li-decline'),
                onPressed: _busy ? null : () => _run('liveInvitationRespond', {'participant_id': invitation['id'], 'decision': 'decline'}),
                child: Text(s.t('li_decline')),
              ),
            ]),
          ]),
        ),
      );
    }
    if (accepted != null) {
      return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Chip(
          key: const Key('li-participating'),
          avatar: const Icon(Icons.check_circle, size: 18),
          label: Text(s.t('li_participating', {'r': _roleText(s, accepted['role'])})),
        ),
        FilledButton.icon(
          key: const Key('li-stage'),
          onPressed: () => context.push('/plateau/${widget.id}'),
          icon: const Icon(Icons.groups_2_outlined),
          label: Text(s.t('stg_join')),
        ),
      ]);
    }
    if (request != null) {
      return Row(key: const Key('li-request'), children: [
        Expanded(child: Text(s.t('li_requestSent'))),
        TextButton(
          key: const Key('li-request-cancel'),
          onPressed: _busy ? null : () => _run('liveInvitationRespond', {'participant_id': request['id'], 'decision': 'cancel'}),
          child: Text(s.t('cancel')),
        ),
      ]);
    }
    if (!widget.signedIn || widget.joinMode != 'request') return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: const Key('li-ask'),
        onPressed: _busy ? null : () => _run('liveJoinRequest', {'id': widget.id, 'role': 'guest'}, done: s.t('li_asked')),
        icon: const Icon(Icons.front_hand_outlined),
        label: Text(s.t('li_ask')),
      ),
    );
  }
}

/// Direct privé : demander l'accès (membre connecté non inscrit).
class LiveAccessRequest extends StatefulWidget {
  const LiveAccessRequest({super.key, required this.id, required this.me, required this.onChanged});
  final String id;
  final List<Map<String, dynamic>> me;
  final Future<void> Function() onChanged;
  @override
  State<LiveAccessRequest> createState() => _LiveAccessRequestState();
}

class _LiveAccessRequestState extends State<LiveAccessRequest> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final pending = widget.me.any((p) => p['role'] == 'viewer' && p['status'] == 'pending');
    if (pending) return Text(s.t('li_accessPending'), key: const Key('li-access-pending'), textAlign: TextAlign.center);
    return FilledButton.icon(
      key: const Key('li-access'),
      onPressed: _busy
          ? null
          : () async {
              setState(() => _busy = true);
              try {
                await AppScope.of(context).api.fn('liveJoinRequest', {'id': widget.id, 'role': 'viewer'});
                if (context.mounted) _snack(context, s.t('li_asked'));
                await widget.onChanged();
              } catch (e) {
                if (context.mounted) _snack(context, errorText(context, e));
              } finally {
                if (mounted) setState(() => _busy = false);
              }
            },
      icon: const Icon(Icons.lock_open),
      label: Text(s.t('li_accessAsk')),
    );
  }
}

/// Producteur en cours de présentation et ses produits.
class CurrentProducerCard extends StatelessWidget {
  const CurrentProducerCard({super.key, required this.producer});
  final Map<String, dynamic> producer;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final products = jsonList(producer['products']);
    final where = [producer['farm'], producer['locality']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · ');
    return Card(
      key: const Key('li-producer'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.t('li_presenting'), style: Theme.of(context).textTheme.labelMedium),
          Text('${producer['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
          if (where.isNotEmpty) Text(where),
          if (products.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: products.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final p = products[i];
                  final img = '${p['image'] ?? ''}';
                  return SizedBox(
                    width: 130,
                    child: InkWell(
                      key: Key('li-product-${p['id']}'),
                      onTap: () => context.push('/fiche/produits/${Uri.encodeComponent('${p['id']}')}'),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.s),
                          child: SizedBox(
                            width: 130,
                            height: 96,
                            child: img.startsWith('https://')
                                ? Image.network(img, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black12))
                                : const ColoredBox(color: Colors.black12, child: Icon(Icons.storefront_outlined)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Flexible(child: Text('${p['name'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis)),
                        if (p['price_xof'] != null) Text(fcfa(context, asInt(p['price_xof'])), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Commentaire épinglé et boutons montrés par l'animateur.
class LiveHighlights extends StatelessWidget {
  const LiveHighlights({super.key, this.pinned, required this.buttons});
  final Map<String, dynamic>? pinned;
  final List<Map<String, dynamic>> buttons;
  @override
  Widget build(BuildContext context) {
    final p = pinned;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p != null)
        Card(
          key: const Key('li-pinned'),
          child: ListTile(
            leading: const Icon(Icons.push_pin_outlined),
            title: Text('${p['author_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${p['body'] ?? ''}'),
          ),
        ),
      if (buttons.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final b in buttons)
            FilledButton.tonal(
              key: Key('li-button-${b['id']}'),
              onPressed: '${b['url'] ?? ''}'.isEmpty ? null : () => openLiveLink(context, '${b['url']}'),
              child: Text('${b['label'] ?? ''}'),
            ),
        ]),
    ]);
  }
}
