// Scanner CORABEILLE (propriétaire, 09/12/2026 : « lancer un scan depuis le widget, les
// raccourcis ou la bulle ; l'appareil photo reconnaît et ouvre dans l'application le besoin
// direct »). Ce fichier comprend ce qui a été lu et dit où aller, sans rien exécuter :
//  - code article CB-XXXXX-XXXXX-K (étiquette, ou lien https://corabeille.com/v/…) → vérification
//    d'authenticité dans l'application (même contrôle que le site, verifyUnit) ;
//  - étiquette de colis (lien /admin/commandes?q=N) → commande dans l'espace équipe, pour les
//    rôles qui gèrent les commandes ; sinon expliqué ;
//  - QR d'un poste de miellerie → écran de la miellerie ;
//  - lien d'un direct → lecteur de l'application ; autre lien CORABEILLE → la page de
//    l'application qui correspond, sinon le site dans le navigateur ;
//  - lien d'un autre site → demandé avant d'ouvrir ; autre texte → affiché (copiable).
// Le serveur garde toutes les vérifications : ici, rien n'autorise quoi que ce soit.
import 'event_link.dart';
import 'poste.dart' show PosteInvitation;
import 'push.dart' show routeForServerUrl;

const kCrockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
final _serial = RegExp(r'^CB[0-9A-HJKMNP-TV-Z]{11}$');

/// Même normalisation que src/lib/serial.ts du site (O→0, I/L→1, sans tirets).
String normalizeSerial(String raw) {
  final c = raw.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
  if (c.length < 2) return c;
  return c.substring(0, 2) + c.substring(2).replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
}

String luhn32Check(String body) {
  var factor = 2;
  var total = 0;
  for (var i = body.length - 1; i >= 0; i--) {
    final code = kCrockford.indexOf(body[i]);
    if (code < 0) return '';
    final addend = factor * code;
    factor = factor == 2 ? 1 : 2;
    total += addend ~/ 32 + addend % 32;
  }
  return kCrockford[(32 - total % 32) % 32];
}

bool isValidSerial(String raw) {
  final s = normalizeSerial(raw);
  return _serial.hasMatch(s) && luhn32Check(s.substring(2, 12)) == s[12];
}

String formatSerial(String raw) {
  final s = normalizeSerial(raw);
  if (s.length != 13) return s;
  return '${s.substring(0, 2)}-${s.substring(2, 7)}-${s.substring(7, 12)}-${s.substring(12)}';
}

enum ScanKind { route, site, external, staffOnly, ticket, text }

class ScanTarget {
  const ScanTarget(this.kind, this.value);
  final ScanKind kind;

  /// Route de l'application, adresse du site ou d'ailleurs, ou texte lu.
  final String value;
  @override
  String toString() => 'ScanTarget($kind, $value)';
}

const kOrderScanRoles = {'admin', 'shop_manager'};
const kEntryScanRoles = {'admin', 'academic_manager', 'commercial_manager', 'marketing_manager'};

bool _corabeille(Uri u) =>
    (u.scheme == 'https' || u.scheme == 'http') &&
    (u.host == 'corabeille.com' || u.host == 'www.corabeille.com');

/// Ce que l'application fait d'un code lu (caméra, appareil photo du téléphone, lien).
ScanTarget understandScan(String raw, {String? role}) {
  final text = raw.trim();
  if (text.isEmpty) return const ScanTarget(ScanKind.text, '');
  if (isValidSerial(text) && text.length <= 20) {
    return ScanTarget(ScanKind.route, '/verifier/${normalizeSerial(text)}');
  }
  // Billet ou badge d'événement : contrôle des entrées pour l'équipe des événements.
  if (RegExp(r'CB-TK-[0-9A-F]{10}').hasMatch(text.toUpperCase())) {
    return kEntryScanRoles.contains(role)
        ? const ScanTarget(ScanKind.route, '/equipe/entrees')
        : ScanTarget(ScanKind.ticket, text);
  }
  // QR d'un poste de miellerie : l'écran demande l'accord de la personne avant de relier l'appareil.
  if (PosteInvitation.parse(text) != null) {
    return ScanTarget(ScanKind.route, Uri(path: '/miellerie', queryParameters: {'poste': text}).toString());
  }
  final uri = Uri.tryParse(text);
  // Lien court d'un événement d'organisation (<adresse>.corabeille.com) : sa page dans l'application.
  final label = uri == null ? null : eventLabelOf(uri);
  if (label != null) return ScanTarget(ScanKind.route, '/e/$label');
  if (uri != null && _corabeille(uri)) {
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.length == 2 && segs[0] == 'v' && isValidSerial(segs[1])) {
      return ScanTarget(ScanKind.route, '/verifier/${normalizeSerial(segs[1])}');
    }
    if (segs.length == 2 && segs[0] == 'admin' && segs[1] == 'commandes') {
      final q = (uri.queryParameters['q'] ?? '').trim();
      if (!kOrderScanRoles.contains(role)) return ScanTarget(ScanKind.staffOnly, q);
      return ScanTarget(
        ScanKind.route,
        q.isEmpty ? '/equipe/commandes' : Uri(path: '/equipe/commandes', queryParameters: {'q': q}).toString(),
      );
    }
    // QR d'une ruche de quarantaine (0199) : écran du détenteur, qui enregistre le scan.
    if (segs.length == 2 && segs[0] == 'urgences' && segs[1] == 'ruches') {
      final qr = (uri.queryParameters['qr'] ?? '').trim().toUpperCase();
      return ScanTarget(
        ScanKind.route,
        RegExp(r'^QR-[0-9A-Z]{4,8}$').hasMatch(qr)
            ? Uri(path: '/urgences/ruches', queryParameters: {'qr': qr}).toString()
            : '/urgences/ruches',
      );
    }
    // QR de connexion d'une télévision : confirmer depuis ce téléphone.
    if (segs.length == 1 && segs[0] == 'tv') {
      final c = (uri.queryParameters['code'] ?? '').trim();
      return ScanTarget(
        ScanKind.route,
        c.isEmpty ? '/tv-connecter' : Uri(path: '/tv-connecter', queryParameters: {'code': c}).toString(),
      );
    }
    // Billet (/billet/<id ou jeton>), QR d'entrée affiché à la porte (/entree/<événement>?k=…),
    // invitation d'un membre (/invitation-evenement/<jeton>) : écrans de l'application.
    if (segs.length == 2 && segs[0] == 'billet' && RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/billet/${segs[1]}');
    }
    if (segs.length == 2 &&
        segs[0] == 'entree' &&
        RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(segs[1]) &&
        RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(uri.queryParameters['k'] ?? '')) {
      return ScanTarget(ScanKind.route, Uri(path: '/entree/${segs[1]}', queryParameters: {'k': uri.queryParameters['k']}).toString());
    }
    // Facture d'une urgence abeilles (lieu privé), lien du payeur.
    if (segs.length == 3 && segs[0] == 'urgences' && segs[1] == 'facture' && RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(segs[2])) {
      return ScanTarget(ScanKind.route, '/urgences/facture/${segs[2]}');
    }
    // Événements d'organisation (25/12/2026) : invitation d'ambassadrice, page d'un événement, places offertes,
    // inscription d'un membre (identifiant ; le lien personnel des personnes sans compte reste sur le site).
    if (segs.length == 3 && segs[0] == 'organisation' && segs[1] == 'invitation' && RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(segs[2])) {
      return ScanTarget(ScanKind.route, '/organisation/invitation/${segs[2]}');
    }
    if (segs.length == 2 && segs[0] == 'e' && RegExp(r'^[a-z0-9-]{3,80}$').hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/e/${segs[1]}');
    }
    final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
    if (segs.length == 2 && segs[0] == 'places-offertes' && uuid.hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/places-offertes/${segs[1]}');
    }
    if (segs.length == 2 && segs[0] == 'mon-inscription' && uuid.hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/mon-inscription/${segs[1]}');
    }
    // Pages publiques (parité du 28/12/2026).
    if (segs.length == 1 && const ['contact', 'services', 'opportunites'].contains(segs[0])) {
      return ScanTarget(ScanKind.route, '/${segs[0]}');
    }
    if (segs.length == 2 && (segs[0] == 'services' || segs[0] == 'opportunites') &&
        RegExp(r'^[a-z0-9-]{1,120}$').hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/${segs[0]}/${segs[1]}');
    }
    // La Bourse CORABEILLE (27/12/2026).
    if (segs.length == 1 && segs[0] == 'bourse') return const ScanTarget(ScanKind.route, '/bourse');
    if (segs.length == 3 && segs[0] == 'bourse' && segs[1] == 'offre' && uuid.hasMatch(segs[2])) {
      return ScanTarget(ScanKind.route, '/bourse/offre/${segs[2]}');
    }
    if (segs.length == 2 && segs[0] == 'membre' && segs[1] == 'bourse') return const ScanTarget(ScanKind.route, '/ma-bourse');
    if (segs.length == 2 && segs[0] == 'membre' && segs[1] == 'organisation') {
      return const ScanTarget(ScanKind.route, '/organisation');
    }
    if (segs.length == 2 && segs[0] == 'invitation-evenement' && RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/invitation-evenement/${segs[1]}');
    }
    if (segs.length == 2 &&
        segs[0] == 'directs' &&
        RegExp(r'^[0-9a-f-]{36}$').hasMatch(segs[1])) {
      return ScanTarget(ScanKind.route, '/direct/${segs[1]}');
    }
    final r = routeForServerUrl(text);
    // routeForServerUrl renvoie le Fil par défaut : seule la page d'accueil y mène vraiment.
    if (r != '/fil' || segs.isEmpty || segs.first == 'fil') return ScanTarget(ScanKind.route, r);
    return ScanTarget(ScanKind.site, uri.replace(scheme: 'https').toString());
  }
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty) {
    return ScanTarget(ScanKind.external, text);
  }
  return ScanTarget(ScanKind.text, text);
}
