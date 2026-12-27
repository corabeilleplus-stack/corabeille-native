// Lien court des programmes d'organisations (27/12/2026) : <adresse>.corabeille.com renvoie, sur le
// serveur, vers corabeille.com/e/<adresse>. Mêmes règles que le site (src/lib/canonical-host.ts) :
// adresse courte de la base (org_slug_ok), un seul niveau, mots réservés du DNS exclus.

const kReservedLabels = {
  'www', 'api', 'app', 'admin', 'e', 'mail', 'smtp', 'ftp', 'cdn', 'static', 'assets', 'membre',
  'gestion', 'livreur', 'producteur', 'terrain', 'boutique', 'corabeille', 'support', 'aide',
  'status', 'dev', 'test', 'staging', 'pay', 'paiement', 'auth', 'login', 'connexion',
  'miel', 'send', 'resend', 'dmarc', 'autodiscover', 'autoconfig',
};

final _slug = RegExp(r'^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$');

/// Adresse courte utilisable aussi comme sous-domaine.
bool isEventLabel(String label) => _slug.hasMatch(label) && !label.contains('--') && !kReservedLabels.contains(label);

/// Lien à partager : sous-domaine si l'organisation l'a choisi, sinon le lien `corabeille.com/e/…`.
String eventLink(String slug, String? linkMode) =>
    linkMode == 'subdomain' && isEventLabel(slug) ? 'https://$slug.corabeille.com' : 'https://corabeille.com/e/$slug';

/// Adresse d'un lien court lu dans un QR code (`https://adresse.corabeille.com/…`), sinon null.
String? eventLabelOf(Uri u) {
  if (u.scheme != 'https' && u.scheme != 'http') return null;
  final host = u.host.toLowerCase();
  if (!host.endsWith('.corabeille.com')) return null;
  final label = host.substring(0, host.length - '.corabeille.com'.length);
  return label.contains('.') || !isEventLabel(label) ? null : label;
}
