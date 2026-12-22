// Commandes vocales de l'application (propriétaire, 08/12/2026 : « des commandes vocales qui
// ouvrent l'application ou appellent une fonction directement selon le profil »). Même règle que
// le site (src/lib/voice-commands.js) : la phrase est comparée à une liste FERMÉE de pages et de
// recherches ; une commande vocale ne fait que naviguer ou chercher — jamais de paiement, d'envoi,
// de suppression ni de changement de réglage (ces gestes restent confirmés au doigt), et le
// serveur reste juge des droits sur chaque page ouverte. Les pages de travail proposées dépendent
// du profil (équipe, livreur, producteur, terrain).
import 'package:flutter/services.dart';

import 'profile.dart';

/// Texte sans accents, sans majuscules ni ponctuation.
String foldVoice(String? s) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæÀÂÄÁÃÅÇÉÈÊËÍÌÎÏÑÓÒÔÖÕÚÙÛÜÝŸŒÆ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoaAAAAAACEEEEIIIINOOOOOUUUUYYOA';
  final b = StringBuffer();
  for (final r in (s ?? '').runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b
      .toString()
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9\s]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

const _leads = [
  'est ce que tu peux',
  'peux tu',
  'je veux voir',
  'je veux aller',
  'je veux',
  'montre moi',
  'affiche moi',
  'emmene moi',
  'amene moi',
  'va dans',
  'va sur',
  'va vers',
  'va a',
  'aller a',
  'aller sur',
  'aller dans',
  'ouvrir',
  'ouvre',
  'affiche',
  'afficher',
  'montre',
  'montrer',
  'voir',
  'please open',
  'open',
  'show me',
  'show',
  'go to',
  'take me to',
  'la page',
  'page',
  'l ecran',
  'ecran',
  'le',
  'la',
  'les',
  'mes',
  'mon',
  'ma',
  'the',
  'my',
  'corabeille',
];
final _search = RegExp(
  r'^(?:recherche[rz]?|cherche[rz]?|trouve[rz]?|search(?: for)?|find|look for)\s+(.+)$',
);

class VoicePlace {
  const VoicePlace(
    this.id,
    this.route,
    this.say, {
    this.when = 'all',
    this.roles,
  });
  final String id;
  final String route;
  final List<String> say;

  /// all | user | guest
  final String when;

  /// Rôles qui ont cette page (null = tout le monde).
  final Set<String>? roles;
}

const kVoicePlaces = [
  VoicePlace('feed', '/fil', [
    'accueil',
    'fil',
    'fil d actualite',
    'actualites',
    'home',
    'feed',
    'news',
  ]),
  VoicePlace('shop', '/boutique', [
    'boutique',
    'magasin',
    'produits',
    'acheter',
    'shop',
    'store',
    'products',
  ]),
  VoicePlace('cart', '/panier', ['panier', 'mon panier', 'cart', 'basket']),
  VoicePlace('orders', '/commandes', [
    'mes commandes',
    'commandes',
    'commande',
    'mes achats',
    'achats',
    'my orders',
    'orders',
  ], when: 'user'),
  VoicePlace('lives', '/directs', [
    'directs',
    'direct',
    'live',
    'lives',
    'en direct',
    'formations',
    'evenements',
    'agenda',
    'events',
    'trainings',
  ]),
  VoicePlace('scan', '/scanner', [
    'scanner',
    'scanne',
    'scan',
    'qr code',
    'code qr',
    'verifier un produit',
    'verifier un pot',
    'scan a code',
    'verify a product',
  ]),
  VoicePlace('bees', '/urgence', [
    'urgence abeilles',
    'urgence abeille',
    'urgence',
    'essaim',
    'abeilles',
    'bee emergency',
    'swarm',
    'emergency',
  ]),
  VoicePlace('account', '/moi', [
    'mon compte',
    'compte',
    'profil',
    'moi',
    'account',
    'profile',
    'me',
  ]),
  VoicePlace('wallet', '/compte/portefeuille', [
    'portefeuille',
    'mon portefeuille',
    'mon argent',
    'mes versements',
    'wallet',
    'my wallet',
    'my money',
  ], when: 'user'),
  VoicePlace('myNumbers', '/compte/numeros', [
    'mes numeros',
    'numero mobile money',
    'mobile money',
    'my numbers',
  ], when: 'user'),
  VoicePlace('quarantineHives', '/urgences/ruches', [
    'ruches de quarantaine',
    'mes ruches de quarantaine',
    'quarantaine',
    'quarantine hives',
  ], when: 'user'),
  VoicePlace('documents', '/mes-documents', [
    'mes documents',
    'documents',
    'recus',
    'factures',
    'my documents',
    'receipts',
  ], when: 'user'),
  VoicePlace('news', '/nouvelles', [
    'nouvelles',
    'lettre d information',
    'newsletter',
  ]),
  VoicePlace('notifications', '/reglages-notifications', [
    'notifications',
    'notification',
    'alertes',
    'reglages des notifications',
  ], when: 'user'),
  VoicePlace('display', '/affichage', [
    'affichage',
    'accessibilite',
    'taille du texte',
    'police',
    'display',
    'accessibility',
    'text size',
  ]),
  VoicePlace('about', '/a-propos', [
    'a propos',
    'mise a jour',
    'version',
    'about',
    'update',
  ]),
  // Espaces de travail selon le profil.
  VoicePlace('staff', '/equipe', [
    'espace equipe',
    'equipe',
    'tableau de bord',
    'mon espace',
    'espace',
    'mon travail',
    'back office',
    'gestion',
    'dashboard',
    'team',
  ], roles: kStaffRoles),
  VoicePlace(
    'staffOrders',
    '/equipe/commandes',
    [
      'commandes',
      'commande',
      'commandes clients',
      'commandes boutique',
      'gestion des commandes',
      'commandes a preparer',
      'preparation',
      'orders',
      'customer orders',
    ],
    roles: {'admin', 'shop_manager'},
  ),
  VoicePlace(
    'courier',
    '/livreur',
    [
      'courses',
      'mes courses',
      'livraisons',
      'livraison',
      'mon espace',
      'espace',
      'mon travail',
      'livreur',
      'deliveries',
      'my deliveries',
    ],
    roles: {'courier'},
  ),
  VoicePlace(
    'producer',
    '/producteur',
    [
      'mes produits',
      'colis',
      'releves',
      'mon espace',
      'espace',
      'mon travail',
      'espace producteur',
      'my products',
      'parcels',
    ],
    roles: {'producer'},
  ),
  VoicePlace(
    'field',
    '/terrain',
    [
      'missions',
      'mes missions',
      'terrain',
      'ruchers',
      'mon espace',
      'espace',
      'mon travail',
      'alertes terrain',
      'field',
      'missions',
    ],
    roles: {'field_technician'},
  ),
];

/// Résultat compris : page à ouvrir (route), recherche (query), ou rien.
class VoiceIntent {
  const VoiceIntent.go(this.route) : query = null;
  const VoiceIntent.search(this.query) : route = '/boutique';
  final String route;
  final String? query;
  bool get isSearch => query != null;
  @override
  String toString() => isSearch ? 'search($query)' : 'go($route)';
}

String _stripLeads(String text) {
  var s = ' $text ';
  var changed = true;
  while (changed) {
    changed = false;
    for (final l in _leads) {
      if (s.startsWith(' $l ')) {
        s = s.substring(l.length + 1);
        changed = true;
      }
    }
  }
  return s.trim();
}

/// Comprend une phrase pour la personne : [role] null = visiteur.
VoiceIntent? understandVoice(String raw, {String? role}) {
  final text = foldVoice(raw);
  if (text.isEmpty) return null;
  final m = _search.firstMatch(text);
  if (m != null) {
    final q = raw
        .trim()
        .replaceFirst(
          RegExp(
            r'^(?:recherche[rz]?|cherche[rz]?|trouve[rz]?|search(?:\s+for)?|find|look\s+for)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'[.!?]+$'), '')
        .trim();
    return VoiceIntent.search(q.isEmpty ? m.group(1)! : q);
  }
  final phrase = _stripLeads(text);
  if (phrase.isEmpty) return null;
  VoicePlace? found;
  var score = 0;
  for (final p in kVoicePlaces) {
    if (p.when == 'user' && role == null) continue;
    if (p.when == 'guest' && role != null) continue;
    if (p.roles != null && (role == null || !p.roles!.contains(role))) continue;
    for (final w in p.say) {
      var sc = phrase == w
          ? 100 + w.length
          : ' $phrase '.contains(' $w ')
          ? w.length
          : 0;
      // Espace de travail du profil : passe avant la page de membre au même mot.
      if (sc > 0 && p.roles != null) sc += 1;
      if (sc > score) {
        score = sc;
        found = p;
      }
    }
  }
  return found == null ? null : VoiceIntent.go(found.route);
}

/// Écoute une phrase avec la reconnaissance vocale d'Android (canal « corabeille/voix »,
/// MainActivity.kt). null : annulé, rien entendu, ou appareil sans reconnaissance vocale.
Future<String?> listenOnce({required bool fr}) async {
  try {
    return await const MethodChannel(
      'corabeille/voix',
    ).invokeMethod<String>('ecouter', {'langue': fr ? 'fr-FR' : 'en-US'});
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}
