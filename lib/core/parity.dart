/// Registre de parité entre le site et l'application : une ligne par page du site.
/// `gap` décrit ce qui reste différent ; vide quand la parité est complète.
library;

/// La page existe-t-elle dans l'application ?
enum Presence { full, partial, absent }

/// Arbitrage retenu pour la page.
enum ParityDecision {
  /// Même parcours dans l'application.
  port,

  /// Même fonction, présentation propre au téléphone (cartes, étapes, feuille du bas).
  adapt,

  /// Reste sur le site, avec une raison écrite dans `gap`.
  webOnly,

  /// À retirer du site et de l'application.
  remove,
}

/// Critique, métier, secondaire.
enum ParityPriority { p0, p1, p2 }

/// Public concerné ; les droits réels restent vérifiés par le serveur.
enum ParityAudience { public, member, courier, producer, agent, trainer, team, admin }

class ParityEntry {
  const ParityEntry(this.web, this.native, this.presence, this.decision, this.priority, this.audience, [this.gap = '']);

  /// Adresse de la page sur le site.
  final String web;

  /// Route de l'application qui rend le même service, ou vide.
  final String native;
  final Presence presence;
  final ParityDecision decision;
  final ParityPriority priority;
  final ParityAudience audience;
  final String gap;
}

/// Réglage rare ou nécessitant un navigateur : l'application renvoie vers la page du site.
class SiteOnlyAction {
  const SiteOnlyAction(this.label, this.path, this.audience);

  /// Clé de texte (voir strings.dart).
  final String label;
  final String path;
  final ParityAudience audience;
}

const kSiteOnlyActions = <SiteOnlyAction>[
  SiteOnlyAction('sio_passkey', '/admin/mon-profil', ParityAudience.admin),
  SiteOnlyAction('sio_card', '/admin/reglages?s=entreprise', ParityAudience.admin),
  SiteOnlyAction('sio_seal', '/admin/reglages?s=entreprise', ParityAudience.admin),
  SiteOnlyAction('sio_messaging', '/admin/reglages?s=communication', ParityAudience.admin),
  SiteOnlyAction('sio_countries', '/admin/reglages?s=services', ParityAudience.admin),
  SiteOnlyAction('sio_charter', '/admin/reglages?s=comptes', ParityAudience.admin),
  SiteOnlyAction('sio_payouts', '/admin/finances?onglet=settings', ParityAudience.admin),
  SiteOnlyAction('sio_company', '/admin/finances', ParityAudience.admin),
  SiteOnlyAction('sio_mailboxes', '/admin/boites', ParityAudience.admin),
  SiteOnlyAction('sio_quotes', '/admin/devis', ParityAudience.admin),
  SiteOnlyAction('sio_bee', '/admin/urgences', ParityAudience.admin),
  SiteOnlyAction('sio_contracts', '/admin/personnel', ParityAudience.admin),
  SiteOnlyAction('sio_export', '/admin/commandes', ParityAudience.admin),
];

const kParity = <ParityEntry>[
  ParityEntry('/', '/fil', Presence.partial, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public, 'Chiffres clés et mentions « j\'aime »'),
  ParityEntry('/a-propos', '/a-propos', Presence.partial, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public, 'Carte des ruchers et partenaires'),
  ParityEntry('/actualites', '/fil', Presence.partial, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public, 'Mentions « j\'aime »'),
  ParityEntry('/admin', '/equipe', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team, 'Journal du domaine et résumé des diagnostics'),
  ParityEntry('/admin/api', '/equipe/echanges', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.admin),
  ParityEntry('/admin/apiculteurs', '/equipe/apiculteurs', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/bienvenue', '/equipe/reglages', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.admin),
  ParityEntry('/admin/blog', '/equipe/articles', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/boites', '/equipe/boites', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team, 'Modèles de réponse, catégories et création de boîte'),
  ParityEntry('/admin/bourse', '/equipe/bourse', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/boutique', '/equipe/stock', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/campagnes', '/equipe/saisons', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/commandes', '/equipe/commandes', Presence.partial, ParityDecision.adapt, ParityPriority.p0, ParityAudience.team, 'Export des commandes'),
  ParityEntry('/admin/contenus', '/equipe/contenus', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/crm', '/equipe/clients', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/devis', '/equipe/devis', Presence.partial, ParityDecision.port, ParityPriority.p1, ParityAudience.team, 'Réglages des devis'),
  ParityEntry('/admin/diagnostics', '/equipe/diagnostics', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/diffusion', '/equipe/diffusion', Presence.partial, ParityDecision.adapt, ParityPriority.p2, ParityAudience.team, 'Journal du domaine'),
  ParityEntry('/admin/documents-messages', '/equipe/documents', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.team),
  ParityEntry('/admin/etiquettes', '/equipe/stock', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/evenements', '/equipe/evenements', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/finances', '/equipe/finances', Presence.partial, ParityDecision.adapt, ParityPriority.p0, ParityAudience.team, 'Comptes de la société et réglages des sorties'),
  ParityEntry('/admin/flotte', '/equipe/livraisons', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.team),
  ParityEntry('/admin/formations', '/equipe/formations', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/formulaires', '/equipe/formulaires', Presence.full, ParityDecision.port, ParityPriority.p2, ParityAudience.team),
  ParityEntry('/admin/images-ia', '/equipe/images-ia', Presence.full, ParityDecision.port, ParityPriority.p2, ParityAudience.team),
  ParityEntry('/admin/logiciels', '/equipe/logiciels', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.team),
  ParityEntry('/admin/marketing', '/equipe/marketing', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/mes-directs', '/equipe/mes-directs', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.trainer, 'Modération des commentaires et présence'),
  ParityEntry('/admin/mes-taches', '/equipe/taches', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team, 'Liste complète des tâches déléguées'),
  ParityEntry('/admin/mon-profil', '/compte', Presence.partial, ParityDecision.adapt, ParityPriority.p0, ParityAudience.team, 'Ajout d\'une clé d\'accès'),
  ParityEntry('/admin/mon-travail', '/equipe/mon-travail', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/notifications', '/notifications', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/opportunites', '/equipe/opportunites', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/organisations', '/equipe/organisations', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/partenaires', '/equipe/partenaires', Presence.full, ParityDecision.port, ParityPriority.p2, ParityAudience.team),
  ParityEntry('/admin/personnel', '/equipe/personnel', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team, 'Modèles de contrat et comptes de la société'),
  ParityEntry('/admin/preferences', '/affichage', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.team),
  ParityEntry('/admin/preparation', '/equipe/preparation', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.team),
  ParityEntry('/admin/prets', '/equipe/prets', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/producteurs', '/equipe/producteurs', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/production', '/equipe/production', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/qr-scan', '/scanner', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/reglages', '/equipe/reglages', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.admin, 'Réglages rares, à faire sur le site'),
  ParityEntry('/admin/ruchers', '/equipe/ruchers', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/services', '/equipe/services', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/stats', '/equipe/statistiques', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.team),
  ParityEntry('/admin/studio', '/equipe/studio', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/terrain', '/equipe/terrain', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/tracabilite', '/equipe/stock', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/admin/urgences', '/equipe/urgences', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.team, 'Réglages des tarifs et des ruches'),
  ParityEntry('/appel/\$id', '/appel/:id', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/application', '/tv-installer', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/attestation/\$code', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Page de contrôle publique ; lien ouvert sur le site depuis l\'attestation'),
  ParityEntry('/billet/\$ref', '/billet/:ref', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/blog', '/fil', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/blog/\$id', '/fiche/:type/:id', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/bourse', '/bourse', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/bourse/offre/\$id', '/bourse/offre/:id', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/boutique', '/boutique', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.public, 'Boutiques proches et pastille « en direct »'),
  ParityEntry('/boutique/\$id', '/fiche/:type/:id', Presence.partial, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public, 'Producteurs du produit et pastille « en direct »'),
  ParityEntry('/camera/\$token', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Lien à usage unique pour un téléphone sans l\'application ; le direct natif passe par /equipe/studio'),
  ParityEntry('/checkout', '/panier', Presence.partial, ParityDecision.port, ParityPriority.p0, ParityAudience.member, 'Paiement par carte bancaire'),
  ParityEntry('/conditions-generales-de-vente', '/a-propos', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/confidentialite', '/a-propos', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/confirmation-inscription', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Arrivée d\'un lien reçu par e-mail ; lien ouvert dans le navigateur'),
  ParityEntry('/connexion', '/compte', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.public),
  ParityEntry('/contact', '/contact', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/demande/\$type', '/contact', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/devis/\$token', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Lien privé envoyé au client sans compte ; lien ouvert dans le navigateur'),
  ParityEntry('/directs/\$id', '/direct/:id', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/e/\$slug', '/e/:slug', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/entree/\$id', '/entree/:event', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.team),
  ParityEntry('/evenements', '/fil', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/evenements/\$id', '/fiche/:type/:id', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/formations', '/fil', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/formations/\$id', '/formations/:id/inscription', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.member),
  ParityEntry('/formulaire/\$id', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Formulaire public rempli sans compte ; le serveur n\'offre pas encore cette lecture à l\'application'),
  ParityEntry('/gestion', '/equipe', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.team),
  ParityEntry('/gestion/activation', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.admin, 'Première clé d\'accès : demande le navigateur ; à faire une fois sur le site'),
  ParityEntry('/gestion/lier', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.admin, 'Accord par clé d\'accès : demande le navigateur ; à faire sur le site'),
  ParityEntry('/invitation', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Arrivée d\'un lien reçu par e-mail ; lien ouvert dans le navigateur'),
  ParityEntry('/invitation-evenement/\$token', '/invitation-evenement/:token', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/liens', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Page de liens pour les réseaux sociaux ; les mêmes liens sont dans le menu de l\'application'),
  ParityEntry('/livreur', '/livreur', Presence.partial, ParityDecision.adapt, ParityPriority.p0, ParityAudience.courier, 'Niveau de batterie'),
  ParityEntry('/livreur/guide', '/guide', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.courier),
  ParityEntry('/livreur/releve', '/livreur/statistiques', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.courier, 'Relevé mensuel à imprimer ; bouton vers le site dans les statistiques'),
  ParityEntry('/materiel', '/materiel', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre', '/moi', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/abonnements', '/mes-abonnements', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/adresses', '/mes-adresses', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/aide', '/aide', Presence.partial, ParityDecision.adapt, ParityPriority.p2, ParityAudience.member, 'Assistant d\'aide'),
  ParityEntry('/membre/aide/\$id', '/aide', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/bourse', '/ma-bourse', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/commandes', '/commandes', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.member),
  ParityEntry('/membre/commandes/\$id', '/commandes/:id', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.member),
  ParityEntry('/membre/diagnostics', '/mes-diagnostics', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/donnees', '/mes-documents', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/favoris', '/mes-favoris', Presence.partial, ParityDecision.port, ParityPriority.p2, ParityAudience.member, 'Réglage des alertes'),
  ParityEntry('/membre/fidelite', '/ma-fidelite', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/formations', '/mes-formations', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.member),
  ParityEntry('/membre/organisation', '/organisation', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/paiements', '/mes-paiements', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/plus', '/moi', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.member),
  ParityEntry('/membre/prets', '/mes-prets', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/profil', '/compte', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/membre/ruchers', '/mes-ruchers', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/mentions-legales', '/a-propos', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/mon-inscription/\$jeton', '/mon-inscription/:id', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/ne-plus-recevoir', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Lien de retrait reçu par e-mail ; lien ouvert dans le navigateur'),
  ParityEntry('/notifications', '/notifications', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/nouvelles', '/nouvelles', Presence.full, ParityDecision.port, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/nouvelles/confirmer', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Lien de confirmation reçu par e-mail ; lien ouvert dans le navigateur'),
  ParityEntry('/opportunites', '/opportunites', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/opportunites/\$slug', '/opportunites/:slug', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/organisation/invitation/\$jeton', '/organisation/invitation/:jeton', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/organiser-un-evenement', '/organisation', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/ouvrir', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Passage du navigateur vers l\'application ; sans objet dans l\'application'),
  ParityEntry('/paiement-echoue', '/panier', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/paiement/carte-retour', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.member, 'Retour du paiement par carte ; suit le paiement par carte, sur le site'),
  ParityEntry('/panier', '/panier', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.member),
  ParityEntry('/parametres', '/affichage', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.member),
  ParityEntry('/payer', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p0, ParityAudience.public, 'Page ouverte par le client en scannant le QR du livreur ; le livreur suit le paiement dans l\'application'),
  ParityEntry('/places-offertes/\$id', '/places-offertes/:id', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.member),
  ParityEntry('/preferences-messages', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Lien privé reçu par e-mail ; lien ouvert dans le navigateur'),
  ParityEntry('/producteur', '/producteur', Presence.full, ParityDecision.adapt, ParityPriority.p1, ParityAudience.producer),
  ParityEntry('/producteur/guide', '/guide', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.producer),
  ParityEntry('/professionnels', '/nouvelles', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/regles', '/a-propos', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/reset-password', '/compte', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.public),
  ParityEntry('/retour-application', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Passage du navigateur vers l\'application ; sans objet dans l\'application'),
  ParityEntry('/services', '/services', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/services/\$slug', '/services/:slug', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/suivi/\$id', '/commandes/:id', Presence.partial, ParityDecision.adapt, ParityPriority.p1, ParityAudience.public, 'Suivi sans compte : lien ouvert dans le navigateur'),
  ParityEntry('/terrain', '/terrain', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.agent),
  ParityEntry('/tv', '/tv-connecter', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.member),
  ParityEntry('/urgence-abeilles', '/urgence', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.public),
  ParityEntry('/urgence-abeilles/suivi', '/urgence', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.public),
  ParityEntry('/urgences/facture/\$token', '/urgences/facture/:token', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/urgences/intervention', '/urgence', Presence.full, ParityDecision.adapt, ParityPriority.p0, ParityAudience.agent),
  ParityEntry('/urgences/organisme/\$token', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p1, ParityAudience.public, 'Lien privé envoyé à un organisme sans compte ; lien ouvert dans le navigateur'),
  ParityEntry('/urgences/partage/\$token', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Lien privé de partage ; lien ouvert dans le navigateur'),
  ParityEntry('/urgences/releve/\$token', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p1, ParityAudience.public, 'Lien privé envoyé à un organisme sans compte ; lien ouvert dans le navigateur'),
  ParityEntry('/urgences/ruches', '/urgences/ruches', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.agent),
  ParityEntry('/v', '/scanner', Presence.full, ParityDecision.adapt, ParityPriority.p2, ParityAudience.public),
  ParityEntry('/v/\$code', '/verifier/:code', Presence.full, ParityDecision.port, ParityPriority.p1, ParityAudience.public),
  ParityEntry('/verification-identite', '/verification-identite', Presence.full, ParityDecision.port, ParityPriority.p0, ParityAudience.member),
  ParityEntry('/verifier/\$code', '', Presence.absent, ParityDecision.webOnly, ParityPriority.p2, ParityAudience.public, 'Contrôle public d\'un document signé ; lien ouvert dans le navigateur'),
];
