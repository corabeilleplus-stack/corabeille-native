// Textes de l'application, en français et en anglais (les mêmes langues relues que le site).
// La langue suit l'appareil : anglais si l'appareil est en anglais, sinon français.
import 'package:flutter/widgets.dart';

class S {
  S(this.lang);
  final String lang;

  static S of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return S(code == 'en' ? 'en' : 'fr');
  }

  static const _t = <String, Map<String, String>>{
    'home': {'fr': 'Accueil', 'en': 'Home'},
    'about': {'fr': 'À propos', 'en': 'About'},
    'welcome': {
      'fr': 'Bienvenue chez CORABEILLE',
      'en': 'Welcome to CORABEILLE',
    },
    'tagline': {
      'fr': 'Miel, produits de la ruche et apiculture au Bénin.',
      'en': 'Honey, hive products and beekeeping in Benin.',
    },
    'online': {
      'fr': 'Connecté au serveur CORABEILLE',
      'en': 'Connected to the CORABEILLE server',
    },
    'offline': {
      'fr':
          'Serveur injoignable. Vérifiez votre connexion puis tirez vers le bas pour réessayer.',
      'en':
          'Server unreachable. Check your connection, then pull down to try again.',
    },
    'news': {'fr': 'Nouveautés', 'en': "What's new"},
    'newsEmpty': {
      'fr': 'Aucune nouveauté pour le moment.',
      'en': 'Nothing new for now.',
    },
    'retry': {'fr': 'Réessayer', 'en': 'Try again'},
    'appVersion': {'fr': "Version de l'application", 'en': 'App version'},
    'serverVersion': {'fr': 'Version du serveur', 'en': 'Server version'},
    'server': {'fr': 'Serveur', 'en': 'Server'},
    'aboutText': {
      'fr':
          "Application native de CORABEILLE, entreprise apicole et agro-industrielle béninoise. Elle s'installe sur téléphone, tablette et ordinateur, et ne travaille qu'avec le serveur officiel corabeille.com.",
      'en':
          'Native app of CORABEILLE, a Beninese beekeeping and agro-industrial company. It installs on phones, tablets and computers, and only works with the official corabeille.com server.',
    },
    'comingSoon': {
      'fr':
          'Les espaces livreur, producteur, technicien terrain et équipe arrivent dans les prochaines versions.',
      'en':
          'The courier, producer, field technician and team spaces arrive in upcoming versions.',
    },
    'feed': {'fr': 'Fil', 'en': 'Feed'},
    'shop': {'fr': 'Boutique', 'en': 'Shop'},
    'lives': {'fr': 'Directs', 'en': 'Lives'},
    'fieldTrackTitle': {'fr': 'CORABEILLE Terrain', 'en': 'CORABEILLE Field'},
    'fieldTrackText': {
      'fr': 'Position partagée avec l\'équipe (cadre accepté)',
      'en': 'Location shared with the team (accepted terms)',
    },
    'fieldTrackConsent': {
      'fr': 'Partage de position : lisez et acceptez le cadre de suivi sur le site.',
      'en': 'Location sharing: read and accept the tracking terms on the website.',
    },
    'fieldTrackOff': {
      'fr': 'Hors mission et hors heures de travail : votre position n\'est pas partagée.',
      'en': 'No mission and outside working hours: your location is not shared.',
    },
    'fieldTrackOn': {'fr': 'Position partagée avec l\'équipe', 'en': 'Location shared with the team'},
    'fieldTrackPaused': {'fr': 'Partage de position en pause', 'en': 'Location sharing paused'},
    'fieldTrackMission': {
      'fr': 'Mission en cours ; sans réseau, le trajet est gardé puis envoyé.',
      'en': 'Mission in progress; without network, the route is kept and sent later.',
    },
    'fieldTrackHours': {'fr': 'Heures de travail', 'en': 'Working hours'},
    'scanTitle': {'fr': 'Scanner un code', 'en': 'Scan a code'},
    'scanHelp': {
      'fr': 'Visez le QR code d\'un pot, d\'un colis, d\'un billet… ou saisissez le code.',
      'en': 'Point at the QR code of a jar, a parcel, a ticket… or type the code.',
    },
    'scanManual': {'fr': 'Code (ex. CB-XXXXX-XXXXX-K)', 'en': 'Code (e.g. CB-XXXXX-XXXXX-K)'},
    'scanGo': {'fr': 'Ouvrir', 'en': 'Open'},
    'scanTorch': {'fr': 'Lampe', 'en': 'Torch'},
    'scanCopy': {'fr': 'Copier', 'en': 'Copy'},
    'scanCameraError': {
      'fr': 'Caméra indisponible : autorisez l\'appareil photo dans les réglages, ou saisissez le code.',
      'en': 'Camera unavailable: allow the camera in settings, or type the code.',
    },
    'scanSiteTitle': {
      'fr': 'Page CORABEILLE à ouvrir sur le site',
      'en': 'CORABEILLE page to open on the website',
    },
    'scanExternalTitle': {
      'fr': 'Lien vers un autre site : ouvrez-le seulement si vous lui faites confiance.',
      'en': 'Link to another website: open it only if you trust it.',
    },
    'scanOpenLink': {'fr': 'Ouvrir le lien', 'en': 'Open the link'},
    'scanStaffOnly': {
      'fr': 'Étiquette de colis : réservée à l\'équipe qui gère les commandes.',
      'en': 'Parcel label: for the team that manages orders.',
    },
    'scanTextTitle': {'fr': 'Code lu', 'en': 'Code read'},
    'verifyTitle': {'fr': 'Vérifier un produit', 'en': 'Verify a product'},
    'verifyAuthentic': {'fr': 'Produit CORABEILLE authentique', 'en': 'Genuine CORABEILLE product'},
    'verifyRecalled': {
      'fr': 'Lot rappelé : ne consommez pas ce produit',
      'en': 'Recalled batch: do not consume this product',
    },
    'verifyVoid': {
      'fr': 'Code annulé : ce code n\'est plus valable',
      'en': 'Cancelled code: this code is no longer valid',
    },
    'verifyUnknown': {
      'fr': 'Code inconnu : ce produit n\'est pas enregistré par CORABEILLE.',
      'en': 'Unknown code: this product is not registered by CORABEILLE.',
    },
    'verifyMalformed': {'fr': 'Code illisible.', 'en': 'Unreadable code.'},
    'verifyProduct': {'fr': 'Produit', 'en': 'Product'},
    'verifyLot': {'fr': 'Lot', 'en': 'Batch'},
    'verifyOrigin': {'fr': 'Origine', 'en': 'Origin'},
    'verifyHarvest': {'fr': 'Récolte', 'en': 'Harvest'},
    'verifyPackaged': {'fr': 'Conditionnement', 'en': 'Packaged'},
    'verifyBestBefore': {'fr': 'À consommer de préférence avant', 'en': 'Best before'},
    'verifyManyChecks': {
      'fr': 'Ce code a déjà été vérifié {n} fois : si vous venez d\'acheter ce produit, signalez-le.',
      'en': 'This code has been checked {n} times: if you just bought this product, report it.',
    },
    'continue': {'fr': 'Continuer', 'en': 'Continue'},
    'acc_menuHint': {'fr': 'Nom, numéro, e-mail, adresse, mot de passe, informations confidentielles', 'en': 'Name, number, e-mail, address, password, confidential information'},
    'acc_export': {'fr': 'Télécharger mes données', 'en': 'Download my data'},
    'acc_exportHint': {'fr': 'Tout ce que CORABEILLE garde sur vous, dans un fichier.', 'en': 'Everything CORABEILLE keeps about you, in one file.'},
    'acc_delete': {'fr': 'Supprimer mon compte', 'en': 'Delete my account'},
    'acc_deleteEmail': {'fr': 'Retapez l\'adresse e-mail du compte', 'en': 'Type the account e-mail again'},
    'acc_deleteReason': {'fr': 'Pourquoi ? (facultatif)', 'en': 'Why? (optional)'},
    'acc_deleteNote': {'fr': 'La connexion est bloquée tout de suite et les données sont effacées après le délai prévu ; les pièces comptables restent gardées 10 ans (loi).', 'en': 'Sign-in is blocked right away and data is erased after the set delay; accounting records are kept 10 years (law).'},
    'acc_deleteDone': {'fr': 'Demande enregistrée. Vous allez être déconnecté.', 'en': 'Request saved. You will be signed out.'},
    'acc_deleteClosed': {'fr': 'La suppression en ligne n\'est pas encore ouverte : contactez CORABEILLE.', 'en': 'Online deletion is not open yet: contact CORABEILLE.'},
    'acc_deleteTeam': {'fr': 'Compte de l\'équipe : la suppression passe par l\'administration.', 'en': 'Team account: deletion goes through the administration.'},
    'n_title': {'fr': 'Notifications', 'en': 'Notifications'},
    'n_unread': {'fr': '{n} notification(s) non lue(s)', 'en': '{n} unread notification(s)'},
    'n_onlyUnread': {'fr': 'Non lues seulement', 'en': 'Unread only'},
    'n_allRead': {'fr': 'Tout marquer comme lu', 'en': 'Mark all as read'},
    'n_empty': {'fr': 'Aucune notification pour le moment.', 'en': 'No notifications yet.'},
    'n_more': {'fr': 'Plus anciennes', 'en': 'Older'},
    'n_see': {'fr': 'Voir', 'en': 'View'},
    'n_answer': {'fr': 'Répondre', 'en': 'Answer'},
    'n_close': {'fr': 'Fermer', 'en': 'Close'},
    'prep_title': {'fr': 'Préparation des commandes', 'en': 'Order preparation'},
    'prep_hint': {'fr': 'Scanner chaque pot pour le rattacher à sa commande', 'en': 'Scan each jar to attach it to its order'},
    'prep_empty': {'fr': 'Aucune commande payée à préparer.', 'en': 'No paid orders to prepare.'},
    'prep_inProgress': {'fr': 'En préparation', 'en': 'Being prepared'},
    'prep_toStart': {'fr': 'À préparer', 'en': 'To prepare'},
    'prep_pickup': {'fr': 'Retrait', 'en': 'Pickup'},
    'prep_note': {'fr': 'Note :', 'en': 'Note:'},
    'prep_added': {'fr': 'Ajouté : {serial}', 'en': 'Added: {serial}'},
    'prep_already': {'fr': 'Déjà dans cette commande : {serial}', 'en': 'Already in this order: {serial}'},
    'prep_removeTitle': {'fr': 'Retirer ce pot de la commande ?', 'en': 'Remove this jar from the order?'},
    'prep_remove': {'fr': 'Retirer', 'en': 'Remove'},
    'prep_notTracked': {'fr': 'Article sans code : à prendre en rayon.', 'en': 'Item without code: take it from the shelf.'},
    'prep_advice': {'fr': 'Lot conseillé : {lot}', 'en': 'Suggested batch: {lot}'},
    'prep_scanAll': {'fr': 'Scannez tous les pots des articles suivis pour terminer la préparation.', 'en': 'Scan every jar of the tracked items to finish preparing.'},
    'prep_ship': {'fr': 'Marquer expédiée', 'en': 'Mark as shipped'},
    'prep_readyPickup': {'fr': 'Prête au retrait', 'en': 'Ready for pickup'},
    'prep_shipped': {'fr': 'Commande terminée : le client est prévenu.', 'en': 'Order done: the customer is notified.'},
    'prep_courier_ready': {'fr': 'Préparation complète : le livreur peut venir la chercher.', 'en': 'Preparation complete: the courier can pick it up.'},
    'prep_courier_waiting': {'fr': 'Préparation complète : en attente du livreur.', 'en': 'Preparation complete: waiting for the courier.'},
    'prep_ask_shop': {'fr': 'Préparation complète : la boutique ou l\'administration valide l\'envoi.', 'en': 'Preparation complete: the shop or the administration confirms shipping.'},
    'stk_title': {'fr': 'Produits et stock', 'en': 'Products and stock'},
    'stk_hint': {'fr': 'Stock, lots, rappels, ajustements', 'en': 'Stock, batches, recalls, adjustments'},
    'stk_search': {'fr': 'Chercher un produit ou une référence', 'en': 'Search a product or reference'},
    'stk_lowOnly': {'fr': 'Stock bas ({n})', 'en': 'Low stock ({n})'},
    'stk_empty': {'fr': 'Aucun produit.', 'en': 'No products.'},
    'stk_tracked': {'fr': 'Suivi par code', 'en': 'Tracked by code'},
    'stk_unpublished': {'fr': 'Non publié', 'en': 'Not published'},
    'stk_inStock': {'fr': 'En stock', 'en': 'In stock'},
    'stk_threshold': {'fr': 'Alerte à {n} ou moins', 'en': 'Alert at {n} or less'},
    'stk_adjust': {'fr': 'Ajuster le stock', 'en': 'Adjust stock'},
    'stk_trackedNote': {'fr': 'Produit suivi par code : le stock suit les lots enregistrés et les pots scannés ; il ne s\'ajuste pas à la main.', 'en': 'Code-tracked product: stock follows registered batches and scanned jars; it is not adjusted by hand.'},
    'stk_lots': {'fr': 'Lots', 'en': 'Batches'},
    'stk_newLot': {'fr': 'Nouveau lot', 'en': 'New batch'},
    'stk_noLots': {'fr': 'Aucun lot enregistré.', 'en': 'No batches registered.'},
    'stk_recalled': {'fr': 'Lot rappelé', 'en': 'Recalled batch'},
    'stk_history': {'fr': 'Mouvements et ventes', 'en': 'Movements and sales'},
    'stk_noHistory': {'fr': 'Aucun mouvement pour le moment.', 'en': 'No movements yet.'},
    'stk_sale': {'fr': 'Vente {order}', 'en': 'Sale {order}'},
    'stk_add': {'fr': 'Ajouter', 'en': 'Add'},
    'stk_remove': {'fr': 'Retirer', 'en': 'Remove'},
    'stk_qty': {'fr': 'Quantité', 'en': 'Quantity'},
    'stk_note': {'fr': 'Motif (ex. inventaire, casse, réception)', 'en': 'Reason (e.g. inventory, breakage, delivery)'},
    'stk_qtyRule': {'fr': 'Quantité entre 1 et 5000.', 'en': 'Quantity between 1 and 5000.'},
    'stk_noteRule': {'fr': 'Indiquez le motif (3 caractères au moins).', 'en': 'Give the reason (3 characters or more).'},
    'stk_adjusted': {'fr': 'Stock ajusté et inscrit dans l\'historique.', 'en': 'Stock adjusted and recorded in the history.'},
    'stk_recall': {'fr': 'Rappeler ce lot', 'en': 'Recall this batch'},
    'stk_recallTitle': {'fr': 'Rappeler ce lot ?', 'en': 'Recall this batch?'},
    'stk_recallWarn': {'fr': 'Les pots de ce lot ne pourront plus être vendus ; les clients qui l\'ont acheté et l\'équipe sont prévenus.', 'en': 'Jars from this batch can no longer be sold; customers who bought it and the team are notified.'},
    'stk_recallReason': {'fr': 'Raison du rappel (5 caractères au moins)', 'en': 'Reason for the recall (5 characters or more)'},
    'stk_recallDone': {'fr': 'Lot rappelé : clients et équipe prévenus.', 'en': 'Batch recalled: customers and team notified.'},
    'stk_units': {'fr': '{n} pots codés', 'en': '{n} coded jars'},
    'stk_u_in_stock': {'fr': 'En stock', 'en': 'In stock'},
    'stk_u_allocated': {'fr': 'Dans une commande', 'en': 'In an order'},
    'stk_u_delivered': {'fr': 'Livrés', 'en': 'Delivered'},
    'stk_u_returned': {'fr': 'Retournés', 'en': 'Returned'},
    'stk_u_void': {'fr': 'Annulés', 'en': 'Cancelled'},
    'acc_title': {'fr': 'Mon compte', 'en': 'My account'},
    'acc_intro': {'fr': 'Chaque changement sensible demande un code à usage unique, envoyé sur votre numéro vérifié (WhatsApp) ou votre e-mail.', 'en': 'Each sensitive change needs a one-time code, sent to your verified number (WhatsApp) or e-mail.'},
    'acc_alertNote': {'fr': 'Une alerte vous est envoyée après chaque changement. Si ce n\'est pas vous, contactez CORABEILLE tout de suite.', 'en': 'You get an alert after each change. If it was not you, contact CORABEILLE right away.'},
    'acc_codeSentTo': {'fr': 'Code envoyé {via} à {to}. Il expire dans 10 minutes.', 'en': 'Code sent {via} to {to}. It expires in 10 minutes.'},
    'acc_viaWhatsapp': {'fr': 'par WhatsApp', 'en': 'by WhatsApp'},
    'acc_viaEmail': {'fr': 'par e-mail', 'en': 'by e-mail'},
    'acc_code6': {'fr': 'Le code a 6 chiffres.', 'en': 'The code has 6 digits.'},
    'acc_name': {'fr': 'Nom et prénoms', 'en': 'Name'},
    'acc_nameNote': {'fr': 'Le nouveau nom est vérifié par l\'administration avant d\'être appliqué.', 'en': 'The new name is checked by the administration before it applies.'},
    'acc_nameSent': {'fr': 'Demande envoyée : l\'équipe vérifie le nouveau nom.', 'en': 'Request sent: the team checks the new name.'},
    'acc_namePending': {'fr': 'En attente de validation : {name}', 'en': 'Awaiting approval: {name}'},
    'acc_phone': {'fr': 'Numéro de téléphone', 'en': 'Phone number'},
    'acc_newPhone': {'fr': 'Nouveau numéro (avec l\'indicatif, ex. +229…)', 'en': 'New number (with country code, e.g. +229…)'},
    'acc_phoneNote': {'fr': 'Un code est envoyé sur l\'ancien numéro, puis un autre sur le nouveau.', 'en': 'A code is sent to the old number, then another to the new one.'},
    'acc_oldPhoneCode': {'fr': 'D\'abord, le code envoyé sur votre numéro actuel :', 'en': 'First, the code sent to your current number:'},
    'acc_phoneDone': {'fr': 'Numéro enregistré et vérifié.', 'en': 'Number saved and verified.'},
    'acc_verified': {'fr': 'Vérifié', 'en': 'Verified'},
    'acc_notVerified': {'fr': 'Non vérifié', 'en': 'Not verified'},
    'acc_email': {'fr': 'Adresse e-mail', 'en': 'E-mail address'},
    'acc_newEmail': {'fr': 'Nouvelle adresse e-mail', 'en': 'New e-mail address'},
    'acc_emailDone': {'fr': 'Adresse e-mail enregistrée.', 'en': 'E-mail address saved.'},
    'acc_place': {'fr': 'Ville et quartier', 'en': 'City and district'},
    'acc_password': {'fr': 'Mot de passe', 'en': 'Password'},
    'acc_withCurrent': {'fr': 'Avec mon mot de passe actuel', 'en': 'With my current password'},
    'acc_withCode': {'fr': 'Je l\'ai oublié : recevoir un code', 'en': 'I forgot it: get a code'},
    'acc_currentPassword': {'fr': 'Mot de passe actuel', 'en': 'Current password'},
    'acc_newPassword': {'fr': 'Nouveau mot de passe', 'en': 'New password'},
    'acc_passwordRule': {'fr': '8 caractères au moins, avec minuscule, majuscule, chiffre et symbole.', 'en': 'At least 8 characters, with lowercase, uppercase, digit and symbol.'},
    'acc_passwordDone': {'fr': 'Mot de passe changé.', 'en': 'Password changed.'},
    'acc_private': {'fr': 'Informations confidentielles', 'en': 'Confidential information'},
    'acc_privateNote': {'fr': 'Facultatives, visibles seulement par vous et l\'administration. Remplacer ou effacer une information déjà donnée demande un code. La pièce d\'identité se dépose sur le site.', 'en': 'Optional, visible only to you and the administration. Replacing or deleting information already given needs a code. The ID document is added on the website.'},
    'acc_privateCount': {'fr': '{n} sur {total} renseignées', 'en': '{n} of {total} filled in'},
    'acc_idOnFile': {'fr': 'Pièce d\'identité enregistrée (…{last4})', 'en': 'ID document on file (…{last4})'},
    'acc_birth': {'fr': 'Date de naissance (AAAA-MM-JJ)', 'en': 'Date of birth (YYYY-MM-DD)'},
    'acc_profession': {'fr': 'Profession', 'en': 'Occupation'},
    'acc_address': {'fr': 'Adresse précise', 'en': 'Exact address'},
    'acc_landmark': {'fr': 'Point de repère', 'en': 'Landmark'},
    'acc_emergencyName': {'fr': 'Personne à prévenir', 'en': 'Emergency contact'},
    'acc_emergencyPhone': {'fr': 'Son numéro', 'en': 'Their number'},
    'acc_backupEmail': {'fr': 'E-mail de secours', 'en': 'Backup e-mail'},
    'acc_saved': {'fr': 'Enregistré.', 'en': 'Saved.'},
    'acc_history': {'fr': 'Historique du compte', 'en': 'Account history'},
    'acc_historyEmpty': {'fr': 'Aucun changement pour le moment.', 'en': 'No changes yet.'},
    'acc_k_password': {'fr': 'Mot de passe changé', 'en': 'Password changed'},
    'acc_k_phone': {'fr': 'Numéro changé', 'en': 'Number changed'},
    'acc_k_email': {'fr': 'Adresse e-mail changée', 'en': 'E-mail changed'},
    'acc_k_name': {'fr': 'Nom changé', 'en': 'Name changed'},
    'acc_k_name_first': {'fr': 'Nom ajouté', 'en': 'Name added'},
    'acc_k_name_request': {'fr': 'Changement de nom demandé', 'en': 'Name change requested'},
    'acc_k_name_approved': {'fr': 'Nouveau nom validé', 'en': 'New name approved'},
    'acc_k_name_rejected': {'fr': 'Changement de nom refusé', 'en': 'Name change refused'},
    'acc_k_place': {'fr': 'Ville et quartier', 'en': 'City and district'},
    'acc_k_private': {'fr': 'Informations confidentielles', 'en': 'Confidential information'},
    'acc_k_viewed_by_admin': {'fr': 'Fiche consultée par l\'administration', 'en': 'Viewed by the administration'},
    'liveVideos': {'fr': 'Vidéos', 'en': 'Videos'},
    'liveNow': {'fr': 'En direct', 'en': 'Live'},
    'liveReplay': {'fr': 'Rediffusion', 'en': 'Replay'},
    'liveEnded': {'fr': 'Terminé', 'en': 'Ended'},
    'liveScheduled': {'fr': 'Programmé', 'en': 'Scheduled'},
    'liveNone': {
      'fr': 'Aucun direct ni rediffusion pour le moment.',
      'en': 'No live or replay at the moment.',
    },
    'liveLogin': {
      'fr': 'Ce direct est réservé aux membres : connectez-vous pour le regarder.',
      'en': 'This live is for members: sign in to watch it.',
    },
    'liveRegistration': {
      'fr': 'Ce direct est réservé aux personnes inscrites à la formation.',
      'en': 'This live is for people registered for the training.',
    },
    'liveReplayExpired': {
      'fr': 'La rediffusion de ce direct n\'est plus disponible.',
      'en': 'The replay of this live is no longer available.',
    },
    'liveNotStarted': {
      'fr': 'La vidéo n\'est pas encore disponible.',
      'en': 'The video is not available yet.',
    },
    'liveVideoError': {
      'fr': 'Lecture impossible pour le moment. Réessayez dans un instant.',
      'en': 'Cannot play right now. Try again in a moment.',
    },
    'liveComments': {'fr': 'Commentaires', 'en': 'Comments'},
    'liveNoComments': {'fr': 'Pas encore de commentaire.', 'en': 'No comments yet.'},
    'liveWrite': {'fr': 'Écrire un commentaire', 'en': 'Write a comment'},
    'liveSend': {'fr': 'Envoyer', 'en': 'Send'},
    'livePlay': {'fr': 'Lire', 'en': 'Play'},
    'livePause': {'fr': 'Pause', 'en': 'Pause'},
    'openOnSite': {'fr': 'Ouvrir sur le site', 'en': 'Open on the website'},
    'livePip': {'fr': 'Image flottante', 'en': 'Picture in picture'},
    'trainings': {'fr': 'Formations', 'en': 'Trainings'},
    'cart': {'fr': 'Panier', 'en': 'Cart'},
    'me': {'fr': 'Moi', 'en': 'Me'},
    'login': {'fr': 'Connexion', 'en': 'Sign in'},
    'events': {'fr': 'Évènements', 'en': 'Events'},
    'articles': {'fr': 'Articles', 'en': 'Articles'},
    'products': {'fr': 'Produits', 'en': 'Products'},
    'search': {'fr': 'Rechercher', 'en': 'Search'},
    'searchHint': {
      'fr': 'Rechercher un produit…',
      'en': 'Search for a product…',
    },
    'emptyShop': {
      'fr': 'Aucun produit publié pour le moment. Revenez bientôt !',
      'en': 'No product published yet. Come back soon!',
    },
    'emptyFeed': {
      'fr':
          'Les nouveautés de CORABEILLE apparaîtront ici dès leur publication.',
      'en': 'CORABEILLE news will appear here as soon as they are published.',
    },
    'emptyList': {
      'fr': 'Rien à afficher pour le moment.',
      'en': 'Nothing to show for now.',
    },
    'noResult': {'fr': 'Aucun résultat.', 'en': 'No results.'},
    'loadMore': {'fr': 'Voir plus', 'en': 'Load more'},
    'outOfStock': {'fr': 'Épuisé', 'en': 'Out of stock'},
    'free': {'fr': 'Gratuit', 'en': 'Free'},
    'addToCart': {'fr': 'Ajouter au panier', 'en': 'Add to cart'},
    'added': {'fr': 'Ajouté au panier', 'en': 'Added to cart'},
    'variants': {'fr': 'Choix disponibles', 'en': 'Available options'},
    'specifications': {'fr': 'Caractéristiques', 'en': 'Specifications'},
    'usageTips': {'fr': 'Conseils d\'utilisation', 'en': 'Usage tips'},
    'instructor': {'fr': 'Formateur', 'en': 'Instructor'},
    'place': {'fr': 'Lieu', 'en': 'Place'},
    'date': {'fr': 'Date', 'en': 'Date'},
    'share': {'fr': 'Partager', 'en': 'Share'},
    'cartEmpty': {'fr': 'Votre panier est vide.', 'en': 'Your cart is empty.'},
    'total': {'fr': 'Total indicatif', 'en': 'Estimated total'},
    'cartNote': {
      'fr':
          'Le montant exact (frais de livraison compris) est calculé par le serveur avant le paiement.',
      'en':
          'The exact amount (delivery included) is calculated by the server before payment.',
    },
    'remove': {'fr': 'Retirer', 'en': 'Remove'},
    'email': {'fr': 'Adresse e-mail', 'en': 'Email address'},
    'password': {'fr': 'Mot de passe', 'en': 'Password'},
    'phone': {'fr': 'Numéro de téléphone', 'en': 'Phone number'},
    'phoneHint': {'fr': '+229 01 00 00 00 00', 'en': '+229 01 00 00 00 00'},
    'byPhone': {'fr': 'Par téléphone', 'en': 'By phone'},
    'byEmail': {'fr': 'Par e-mail', 'en': 'By email'},
    'sendCode': {'fr': 'Recevoir un code', 'en': 'Get a code'},
    'codeSent': {
      'fr': 'Code envoyé par WhatsApp (ou SMS).',
      'en': 'Code sent by WhatsApp (or SMS).',
    },
    'code': {'fr': 'Code reçu', 'en': 'Code received'},
    'confirm': {'fr': 'Confirmer', 'en': 'Confirm'},
    'signIn': {'fr': 'Se connecter', 'en': 'Sign in'},
    'signOut': {'fr': 'Se déconnecter', 'en': 'Sign out'},
    'loginIntro': {
      'fr': 'Connectez-vous avec le même compte que sur le site.',
      'en': 'Sign in with the same account as on the website.',
    },
    'hello': {'fr': 'Bonjour {name}', 'en': 'Hello {name}'},
    'myOrders': {'fr': 'Mes commandes', 'en': 'My orders'},
    'noOrders': {
      'fr': 'Vous n\'avez pas encore de commande.',
      'en': 'You have no orders yet.',
    },
    'order': {'fr': 'Commande {n}', 'en': 'Order {n}'},
    'paid': {'fr': 'Payée', 'en': 'Paid'},
    'unpaid': {'fr': 'Non payée', 'en': 'Unpaid'},
    'steps': {'fr': 'Étapes', 'en': 'Steps'},
    'items': {'fr': 'Articles', 'en': 'Items'},
    'accountIncomplete': {
      'fr': 'Complétez votre compte',
      'en': 'Complete your account',
    },
    'accountMissing': {
      'fr':
          'Il manque : {list}. Ces informations sont obligatoires pour commander.',
      'en': 'Missing: {list}. This information is required to order.',
    },
    'm_name': {'fr': 'nom et prénoms', 'en': 'last and first names'},
    'm_phone': {'fr': 'téléphone vérifié', 'en': 'verified phone'},
    'm_city': {'fr': 'ville', 'en': 'city'},
    'm_district': {'fr': 'quartier', 'en': 'district'},
    'spaces': {'fr': 'Vos espaces', 'en': 'Your spaces'},
    'space_membre': {'fr': 'Membre', 'en': 'Member'},
    'space_livreur': {'fr': 'Livreur', 'en': 'Courier'},
    'space_producteur': {'fr': 'Producteur', 'en': 'Producer'},
    'space_terrain': {'fr': 'Technicien terrain', 'en': 'Field technician'},
    'space_equipe': {'fr': 'Équipe CORABEILLE', 'en': 'CORABEILLE team'},
    'role_admin': {'fr': 'Administrateur', 'en': 'Administrator'},
    'role_operations_manager': {'fr': 'Responsable des opérations terrain', 'en': 'Field operations manager'},
    'role_academic_manager': {'fr': 'Gestionnaire académique', 'en': 'Academic manager'},
    'role_commercial_manager': {'fr': 'Gestionnaire commercial', 'en': 'Sales manager'},
    'role_shop_manager': {'fr': 'Gestionnaire boutique', 'en': 'Shop manager'},
    'role_trainer': {'fr': 'Formateur', 'en': 'Trainer'},
    'role_marketing_manager': {'fr': 'Responsable marketing', 'en': 'Marketing manager'},
    'role_accountant': {'fr': 'Comptable', 'en': 'Accountant'},
    'role_member': {'fr': 'Membre', 'en': 'Member'},
    'role_courier': {'fr': 'Livreur', 'en': 'Courier'},
    'role_producer': {'fr': 'Producteur partenaire', 'en': 'Partner producer'},
    'role_field_technician': {'fr': 'Technicien terrain', 'en': 'Field technician'},
    'role_partner': {'fr': 'Partenaire', 'en': 'Partner'},
    'role_ambassador': {'fr': 'Ambassadeur', 'en': 'Ambassador'},
    'staffTodo': {'fr': 'À faire', 'en': 'To do'},
    'staffTodoEmpty': {'fr': 'Rien en attente pour votre rôle.', 'en': 'Nothing waiting for your role.'},
    'staffTasks': {'fr': 'Mes tâches', 'en': 'My tasks'},
    'staffTasksEmpty': {'fr': 'Aucune tâche ouverte qui vous est confiée.', 'en': 'No open task assigned to you.'},
    'staffFigures': {'fr': 'Chiffres des 7 derniers jours', 'en': 'Last 7 days'},
    'dueOn': {'fr': 'Pour le {date}', 'en': 'Due {date}'},
    'openBackOffice': {'fr': 'Ouvrir le back-office complet sur le site', 'en': 'Open the full back office on the website'},
    'staffNativeSoon': {'fr': 'Les écrans de travail (commandes, stock, finances…) arrivent dans l\'application rôle par rôle ; en attendant, chaque ligne ouvre sa page sur corabeille.com.', 'en': 'Work screens (orders, stock, finance…) are coming to the app role by role; meanwhile each line opens its page on corabeille.com.'},
    'staffSecurityTitle': {'fr': 'Vérification de sécurité requise', 'en': 'Security check required'},
    'staffSecurityText': {'fr': 'Votre rôle demande une connexion sécurisée ou la vérification du lieu de travail pour cette session. Terminez-la sur corabeille.com, puis revenez ici.', 'en': 'Your role requires a secure sign-in or a workplace check for this session. Complete it on corabeille.com, then come back here.'},
    'staffSecurityGo': {'fr': 'Faire la vérification sur le site', 'en': 'Do the check on the website'},
    'todo_orders_to_prepare': {'fr': 'Commandes à préparer', 'en': 'Orders to prepare'},
    'todo_refunds_submitted': {'fr': 'Remboursements à examiner', 'en': 'Refunds to review'},
    'todo_low_stock': {'fr': 'Produits en stock bas', 'en': 'Low-stock products'},
    'todo_diagnostics_new': {'fr': 'Nouveaux diagnostics', 'en': 'New diagnostics'},
    'todo_formations_draft': {'fr': 'Formations en brouillon', 'en': 'Draft trainings'},
    'todo_blog_drafts': {'fr': 'Articles en brouillon', 'en': 'Draft articles'},
    'todo_contacts_new': {'fr': 'Nouveaux contacts', 'en': 'New contacts'},
    'todo_task_requests': {'fr': 'Demandes de tâches', 'en': 'Task requests'},
    'todo_invitations_pending': {'fr': 'Invitations en attente', 'en': 'Pending invitations'},
    'todo_place_requests': {'fr': 'Demandes de lieu de travail', 'en': 'Workplace requests'},
    'todo_mandates_ending': {'fr': 'Mandats bientôt terminés', 'en': 'Mandates ending soon'},
    'pulse_sales_revenue': {'fr': 'Ventes payées', 'en': 'Paid sales'},
    'pulse_sales_orders': {'fr': 'Commandes payées', 'en': 'Paid orders'},
    'pulse_orders_to_handle': {'fr': 'Commandes à traiter', 'en': 'Orders to handle'},
    'pulse_refunds': {'fr': 'Remboursements à examiner', 'en': 'Refunds to review'},
    'pulse_delivery_active': {'fr': 'Livraisons en cours', 'en': 'Deliveries in progress'},
    'pulse_field_missions': {'fr': 'Missions terrain ouvertes', 'en': 'Open field missions'},
    'pulse_field_alerts': {'fr': 'Alertes terrain ouvertes', 'en': 'Open field alerts'},
    'pulse_diagnostics': {'fr': 'Diagnostics ouverts', 'en': 'Open diagnostics'},
    'pulse_beekeepers': {'fr': 'Apiculteurs à examiner', 'en': 'Beekeepers to review'},
    'pulse_training': {'fr': 'Inscriptions aux formations', 'en': 'Training registrations'},
    'pulse_contacts': {'fr': 'Nouveaux contacts', 'en': 'New contacts'},
    'pulse_social': {'fr': 'Publications diffusées', 'en': 'Posts published'},
    'openFullSpace': {'fr': 'Ouvrir mon espace complet sur le site', 'en': 'Open my full space on the website'},
    'spaceNativeSoon': {'fr': 'Les écrans de travail détaillés arrivent dans l\'application ; en attendant, votre espace complet s\'ouvre sur corabeille.com.', 'en': 'Detailed work screens are coming to the app; meanwhile your full space opens on corabeille.com.'},
    'producerClosed': {'fr': 'L\'espace producteurs n\'est pas encore ouvert par CORABEILLE.', 'en': 'The producer space is not open yet.'},
    'producerProducts': {'fr': 'Produits en vente', 'en': 'Products on sale'},
    'producerPending': {'fr': 'Produits en examen', 'en': 'Products under review'},
    'producerPickups': {'fr': 'Colis à préparer', 'en': 'Parcels to prepare'},
    'producerStatements': {'fr': 'Relevés à payer', 'en': 'Statements to be paid'},
    'fieldNotAgent': {'fr': 'Votre compte n\'est pas encore activé comme technicien terrain.', 'en': 'Your account is not yet activated as a field technician.'},
    'fieldMissions': {'fr': 'Missions à faire', 'en': 'Missions to do'},
    'fieldAlerts': {'fr': 'Alertes ouvertes', 'en': 'Open alerts'},
    'teamLogin': {'fr': 'Connexion équipe (gestion)', 'en': 'Team sign-in (management)'},
    'teamLoginTitle': {'fr': 'Connexion de l\'équipe', 'en': 'Team sign-in'},
    'teamLoginSteps': {'fr': '1. La page de gestion s\'ouvre dans votre navigateur.\n2. Connectez-vous si besoin (empreinte + code à 6 chiffres).\n3. Touchez « Autoriser avec mon empreinte ».\n4. Revenez ici : l\'application se connecte toute seule.', 'en': '1. The management page opens in your browser.\n2. Sign in if needed (fingerprint + 6-digit code).\n3. Tap “Allow with my fingerprint”.\n4. Come back here: the app signs in by itself.'},
    'teamLoginOpen': {'fr': 'Ouvrir la page de gestion', 'en': 'Open the management page'},
    'teamLoginDone': {'fr': 'J\'ai autorisé, vérifier maintenant', 'en': 'I allowed it, check now'},
    'teamLoginDenied': {'fr': 'Demande refusée dans la gestion. Rien n\'a été connecté.', 'en': 'Request refused in management. Nothing was signed in.'},
    'teamLoginExpired': {'fr': 'La demande a expiré (2 minutes) ou a déjà servi. Recommencez.', 'en': 'The request expired (2 minutes) or was already used. Start again.'},
    'teamLoginNote': {'fr': 'Réservé aux comptes de gestion CORABEILLE. Votre empreinte et votre code restent sur le site : l\'application ne les voit jamais.', 'en': 'For CORABEILLE management accounts only. Your fingerprint and code stay on the website: the app never sees them.'},
    'codeHelpWhatsapp': {'fr': 'Le code arrive par WhatsApp sur ce numéro (vérifiez que WhatsApp y est installé), en général en moins d\'une minute.', 'en': 'The code arrives by WhatsApp on this number (make sure WhatsApp is installed on it), usually within a minute.'},
    'codeResent': {'fr': 'Nouveau code envoyé : seul le dernier code reçu est valable.', 'en': 'New code sent: only the latest code is valid.'},
    'resendIn': {'fr': 'Renvoyer le code dans {s} s', 'en': 'Resend the code in {s} s'},
    'resendCode': {'fr': 'Renvoyer le code', 'en': 'Resend the code'},
    'updateDownloading': {'fr': 'Téléchargement de la mise à jour… {p}', 'en': 'Downloading the update… {p}'},
    'updateVerifying': {'fr': 'Vérification du fichier officiel…', 'en': 'Checking the official file…'},
    'updatePermission': {'fr': 'Autorisez CORABEILLE à installer ses mises à jour dans le réglage qui s\'ouvre, puis revenez ici.', 'en': 'Allow CORABEILLE to install its updates in the setting that opens, then come back here.'},
    'updateReady': {'fr': 'Touchez « Installer » dans la fenêtre d\'Android pour terminer.', 'en': 'Tap “Install” in the Android window to finish.'},
    'updateInstallFailed': {'fr': 'Mise à jour interrompue (réseau ou fichier non conforme). Réessayez.', 'en': 'Update interrupted (network or file mismatch). Try again.'},
    'updateNoticeTitle': {'fr': 'Nouvelle version de CORABEILLE', 'en': 'New CORABEILLE version'},
    'updateNoticeBody': {'fr': 'La version {v} est prête : touchez pour l\'installer.', 'en': 'Version {v} is ready: tap to install it.'},
    'unlockFailed': {'fr': 'Déverrouillage non abouti. Réessayez avec votre empreinte, votre visage ou le code de votre téléphone.', 'en': 'Unlock not completed. Try again with your fingerprint, face or phone code.'},
    'signOutInstead': {'fr': 'Me déconnecter à la place', 'en': 'Sign out instead'},
    'biometricNone': {'fr': 'Ce téléphone n\'a ni empreinte, ni visage, ni code de verrouillage : ajoutez-en un dans les réglages du téléphone pour verrouiller CORABEILLE.', 'en': 'This phone has no fingerprint, face or screen lock: add one in the phone settings to lock CORABEILLE.'},
    'notifSettings': {'fr': 'Notifications', 'en': 'Notifications'},
    'notifPhone': {'fr': 'Notifications sur ce téléphone', 'en': 'Notifications on this phone'},
    'notifAllowed': {'fr': 'Autorisées', 'en': 'Allowed'},
    'notifBlocked': {'fr': 'Bloquées : touchez pour les autoriser', 'en': 'Blocked: tap to allow them'},
    'notifRegistered': {'fr': 'Ce téléphone est inscrit : il reçoit les alertes de votre compte.', 'en': 'This phone is registered: it receives your account alerts.'},
    'notifNotRegistered': {'fr': 'Ce téléphone n\'est pas encore inscrit (autorisez les notifications, puis rouvrez l\'application).', 'en': 'This phone is not registered yet (allow notifications, then reopen the app).'},
    'notifUnsupported': {'fr': 'Les notifications du téléphone arrivent sur Android ; sur cet appareil, retrouvez-les dans l\'application.', 'en': 'Phone notifications work on Android; on this device, find them in the app.'},
    'notifSound': {'fr': 'Son des notifications', 'en': 'Notification sound'},
    'notifFamilies': {'fr': 'Ce que je reçois', 'en': 'What I receive'},
    'notifLocked': {'fr': 'Toujours envoyé (sécurité du compte)', 'en': 'Always sent (account security)'},
    'notifTest': {'fr': 'Envoyer une notification d\'essai', 'en': 'Send a test notification'},
    'notifTestSent': {'fr': 'Envoyée à {n} téléphone(s) : elle arrive dans quelques secondes.', 'en': 'Sent to {n} phone(s): it arrives in a few seconds.'},
    'notifTestNone': {'fr': 'Aucun téléphone inscrit pour votre compte : autorisez les notifications puis rouvrez l\'application.', 'en': 'No phone registered for your account: allow notifications then reopen the app.'},
    'notifTestNotReady': {'fr': 'Le serveur n\'a pas encore sa clé Firebase : prévenez l\'administration.', 'en': 'The server does not have its Firebase key yet: tell the administration.'},
    'cat_commandes': {'fr': 'Commandes et boutique', 'en': 'Orders and shop'},
    'cat_livraisons': {'fr': 'Livraisons', 'en': 'Deliveries'},
    'cat_paiements': {'fr': 'Paiements et finances', 'en': 'Payments and finance'},
    'cat_prets': {'fr': 'Prêts de matériel', 'en': 'Equipment loans'},
    'cat_terrain': {'fr': 'Terrain, ruchers et tâches', 'en': 'Field, apiaries and tasks'},
    'cat_formations': {'fr': 'Formations, événements et directs', 'en': 'Trainings, events and lives'},
    'cat_messages': {'fr': 'Messages et échanges', 'en': 'Messages and conversations'},
    'cat_diffusion': {'fr': 'Publications et réseaux', 'en': 'Posts and social networks'},
    'cat_app': {'fr': 'Nouvelles versions de l\'application', 'en': 'New app versions'},
    'cat_annonces': {'fr': 'Annonces de CORABEILLE', 'en': 'CORABEILLE announcements'},
    'cat_compte': {'fr': 'Compte et sécurité', 'en': 'Account and security'},
    'cat_autres': {'fr': 'Autres', 'en': 'Other'},
    'allow': {'fr': 'Autoriser', 'en': 'Allow'},
    'staffOrders': {'fr': 'Commandes', 'en': 'Orders'},
    'ordersSearch': {'fr': 'N° de commande, nom, téléphone ou e-mail', 'en': 'Order no., name, phone or e-mail'},
    'ordersCount': {'fr': '{n} commande(s)', 'en': '{n} order(s)'},
    'ordersEmpty': {'fr': 'Aucune commande pour ce filtre.', 'en': 'No order for this filter.'},
    'of_all': {'fr': 'Toutes', 'en': 'All'},
    'of_received': {'fr': 'Reçues', 'en': 'Received'},
    'of_confirmed': {'fr': 'Confirmées', 'en': 'Confirmed'},
    'of_preparing': {'fr': 'En préparation', 'en': 'Being prepared'},
    'of_shipped': {'fr': 'Expédiées', 'en': 'Shipped'},
    'of_delivered': {'fr': 'Livrées', 'en': 'Delivered'},
    'of_unpaid': {'fr': 'Non payées', 'en': 'Unpaid'},
    'of_to_refund': {'fr': 'À rembourser', 'en': 'To refund'},
    'of_cancelled': {'fr': 'Annulées', 'en': 'Cancelled'},
    'paidVerified': {'fr': 'Paiement vérifié', 'en': 'Payment verified'},
    'paidNot': {'fr': 'Paiement non vérifié', 'en': 'Payment not verified'},
    'orderLate': {'fr': 'En retard', 'en': 'Late'},
    'unitsToScan': {'fr': 'Articles à scanner', 'en': 'Items to scan'},
    'customer': {'fr': 'Client', 'en': 'Customer'},
    'dm_delivery': {'fr': 'Livraison', 'en': 'Delivery'},
    'dm_pickup': {'fr': 'Retrait sur place', 'en': 'Pickup'},
    'dm_none': {'fr': 'Sans livraison', 'en': 'No delivery'},
    'courierInCharge': {'fr': 'confiée à un livreur', 'en': 'assigned to a courier'},
    'subtotal': {'fr': 'Sous-total', 'en': 'Subtotal'},
    'shipping': {'fr': 'Livraison', 'en': 'Delivery'},
    'orderNotes': {'fr': 'Note du client', 'en': 'Customer note'},
    'orderNext': {'fr': 'Étape suivante', 'en': 'Next step'},
    'orderMoveTo': {'fr': 'Passer à « {state} »', 'en': 'Move to “{state}”'},
    'orderMoveTitle': {'fr': 'Passer la commande à « {state} » ?', 'en': 'Move the order to “{state}”?'},
    'orderMoveText': {'fr': 'Le client est prévenu de cette étape (espace membre, notification, WhatsApp s\'il l\'a accepté).', 'en': 'The customer is told about this step (member space, notification, WhatsApp if accepted).'},
    'orderMoved': {'fr': 'Commande passée à « {state} ».', 'en': 'Order moved to “{state}”.'},
    'orderCancel': {'fr': 'Annuler la commande', 'en': 'Cancel the order'},
    'orderNoMove': {'fr': 'Aucune étape possible pour l\'instant (paiement à vérifier, articles à scanner ou course confiée à un livreur).', 'en': 'No step possible for now (payment to verify, items to scan or delivery handled by a courier).'},
    'orderHistory': {'fr': 'Historique', 'en': 'History'},
    'orderNoHistory': {'fr': 'Aucun changement enregistré.', 'en': 'No change recorded.'},
    'cancel': {'fr': 'Annuler', 'en': 'Cancel'},
    'workAreas': {'fr': 'Espaces de travail', 'en': 'Work areas'},
    'workOnSite': {'fr': 'Sur le site', 'en': 'On the website'},
    'd_phoneBubble': {'fr': 'Bulle abeille sur tout le téléphone', 'en': 'Bee bubble over other apps'},
    'd_phoneBubbleHelp': {'fr': 'Quand vous quittez CORABEILLE, une abeille reste au-dessus des autres applications : ouverture rapide et urgence abeilles. Android demande l\'autorisation « Afficher par-dessus d\'autres applis ».', 'en': 'When you leave CORABEILLE, a bee stays over other apps: quick open and bee emergency. Android asks for the “Display over other apps” permission.'},
    'voiceTitle': {'fr': 'Commande vocale', 'en': 'Voice command'},
    'voiceHint': {'fr': 'Ex. : « commandes », « chercher miel de forêt », « urgence abeilles »', 'en': 'E.g. “orders”, “search forest honey”, “bee emergency”'},
    'voiceGo': {'fr': 'Ouvrir', 'en': 'Open'},
    'voiceNotUnderstood': {'fr': 'Je n\'ai pas compris « {text} ». Dites par exemple « boutique », « mes commandes » ou « chercher miel ».', 'en': 'I did not understand “{text}”. Say for example “shop”, “my orders” or “search honey”.'},
    'shareTitle': {'fr': 'Partagé vers CORABEILLE', 'en': 'Shared to CORABEILLE'},
    'shareSearchShop': {'fr': 'Chercher dans la boutique', 'en': 'Search the shop'},
    'shareSearchOrders': {'fr': 'Chercher une commande', 'en': 'Search an order'},
    'shareBees': {'fr': 'Signaler un essaim avec ce texte', 'en': 'Report a swarm with this text'},
    'shareOpenUnderstood': {'fr': 'Ouvrir la page correspondante', 'en': 'Open the matching page'},
    'ordersMemberOnly': {'fr': 'Ce compte est un compte de travail (équipe, livreur, producteur ou terrain) : il ne fait pas d\'achats. Les commandes des clients se gèrent dans votre espace (Espace équipe → Commandes).', 'en': 'This is a work account (team, courier, producer or field): it does not make purchases. Customer orders are handled in your space (Team space → Orders).'},
    'goToMySpace': {'fr': 'Aller à mon espace', 'en': 'Go to my space'},
    'd_permissionsDesktop': {'fr': 'Sur ordinateur, les accès (micro, caméra, position, notifications) se règlent dans les paramètres du système, qui vont s\'ouvrir.', 'en': 'On a computer, access (microphone, camera, location, notifications) is set in the system settings, which will open.'},
    'notifBattery': {'fr': 'Ne pas endormir CORABEILLE', 'en': 'Do not put CORABEILLE to sleep'},
    'notifBatteryHelp': {'fr': 'Votre téléphone peut retarder ou bloquer les notifications en veille. Touchez pour autoriser CORABEILLE à fonctionner en arrière-plan.', 'en': 'Your phone may delay or block notifications when idle. Tap to let CORABEILLE run in the background.'},
    'callJoining': {'fr': 'Connexion à l\'appel…', 'en': 'Joining the call…'},
    'callWaiting': {'fr': 'En attente de l\'autre personne…', 'en': 'Waiting for the other person…'},
    'callMute': {'fr': 'Couper le micro', 'en': 'Mute'},
    'callUnmute': {'fr': 'Rétablir le micro', 'en': 'Unmute'},
    'callCamOff': {'fr': 'Couper la caméra', 'en': 'Turn camera off'},
    'callCamOn': {'fr': 'Rétablir la caméra', 'en': 'Turn camera on'},
    'callFlip': {'fr': 'Changer de caméra', 'en': 'Switch camera'},
    'callHangUp': {'fr': 'Raccrocher', 'en': 'Hang up'},
    'callTeam': {'fr': 'Appel vidéo avec l\'équipe', 'en': 'Video call with the team'},
    'mySpace': {'fr': 'Mon espace', 'en': 'My space'},
    'spaceSoon': {
      'fr': 'Cet espace arrive dans une prochaine version de l\'application.',
      'en': 'This space arrives in an upcoming version of the app.',
    },
    'security': {'fr': 'Sécurité', 'en': 'Security'},
    'biometric': {
      'fr': 'Verrouiller l\'application (empreinte, visage ou code du téléphone)',
      'en': 'Lock the app (fingerprint, face or phone code)',
    },
    'biometricReason': {
      'fr': 'Déverrouiller CORABEILLE',
      'en': 'Unlock CORABEILLE',
    },
    'unlock': {'fr': 'Déverrouiller', 'en': 'Unlock'},
    'locked': {'fr': 'Application verrouillée', 'en': 'App locked'},
    'error': {'fr': 'Une erreur est survenue.', 'en': 'Something went wrong.'},
    'contact': {'fr': 'Nous contacter', 'en': 'Contact us'},
    'st_received': {'fr': 'Reçue', 'en': 'Received'},
    'st_confirmed': {'fr': 'Confirmée', 'en': 'Confirmed'},
    'st_preparing': {'fr': 'En préparation', 'en': 'Being prepared'},
    'st_shipped': {'fr': 'Expédiée', 'en': 'Shipped'},
    'st_delivered': {'fr': 'Livrée', 'en': 'Delivered'},
    'st_cancelled': {'fr': 'Annulée', 'en': 'Cancelled'},
    'checkout': {'fr': 'Commander', 'en': 'Checkout'},
    'checkoutTitle': {'fr': 'Ma commande', 'en': 'My order'},
    'loginToOrder': {
      'fr': 'Connectez-vous (onglet Moi) pour commander.',
      'en': 'Sign in (Me tab) to order.',
    },
    'completeToOrder': {
      'fr': 'Complétez votre compte (onglet Moi) pour commander.',
      'en': 'Complete your account (Me tab) to order.',
    },
    'fullName': {'fr': 'Nom complet', 'en': 'Full name'},
    'emailRequired': {
      'fr': 'Adresse e-mail (pour la confirmation)',
      'en': 'Email address (for the confirmation)',
    },
    'deliveryMode': {'fr': 'Livraison ou retrait', 'en': 'Delivery or pickup'},
    'modeDelivery': {'fr': 'Livraison', 'en': 'Delivery'},
    'modePickup': {'fr': 'Retrait sur place', 'en': 'Pickup'},
    'pickupAt': {'fr': 'Retrait : {address}', 'en': 'Pickup: {address}'},
    'address': {
      'fr': 'Adresse de livraison (quartier, repère…)',
      'en': 'Delivery address (district, landmark…)',
    },
    'zone': {'fr': 'Zone de livraison', 'en': 'Delivery area'},
    'myPosition': {'fr': 'Utiliser ma position', 'en': 'Use my location'},
    'positionOk': {'fr': 'Position enregistrée', 'en': 'Location saved'},
    'positionDenied': {
      'fr': 'Position refusée : autorisez-la dans les réglages de l\'appareil.',
      'en': 'Location refused: allow it in the device settings.',
    },
    'feeOnQuote': {
      'fr': 'Frais de livraison communiqués par l\'équipe avant l\'envoi.',
      'en': 'Delivery fee sent by the team before dispatch.',
    },
    'notes': {'fr': 'Remarque (facultatif)', 'en': 'Note (optional)'},
    'continuePay': {
      'fr': 'Continuer vers le paiement',
      'en': 'Continue to payment',
    },
    'fillRequired': {
      'fr': 'Remplissez les champs obligatoires.',
      'en': 'Fill in the required fields.',
    },
    'amountDue': {'fr': 'À payer', 'en': 'Amount due'},
    'reservedUntil': {
      'fr': 'Vos articles sont réservés jusqu\'à {time}.',
      'en': 'Your items are reserved until {time}.',
    },
    'momoNumber': {
      'fr': 'Numéro Mobile Money (MTN ou Moov)',
      'en': 'Mobile Money number (MTN or Moov)',
    },
    'momoHelp': {
      'fr':
          'Numéro béninois à 10 chiffres, par exemple 01 97 00 00 00. L\'opérateur est reconnu automatiquement.',
      'en':
          '10-digit Beninese number, e.g. 01 97 00 00 00. The operator is detected automatically.',
    },
    'pay': {'fr': 'Payer', 'en': 'Pay'},
    'approveOnPhone': {
      'fr': 'Validez le paiement sur votre téléphone {operator}',
      'en': 'Approve the payment on your {operator} phone',
    },
    'approveHelp': {
      'fr':
          'Une demande arrive sur ce numéro : tapez votre code secret pour accepter. Ne fermez pas l\'application.',
      'en':
          'A request arrives on this number: enter your PIN to accept. Do not close the app.',
    },
    'secureNote': {
      'fr': 'Paiement Mobile Money sécurisé via pawaPay — MTN et Moov',
      'en': 'Secure Mobile Money payment via pawaPay — MTN and Moov',
    },
    'paySoonTitle': {
      'fr': 'Paiement en ligne bientôt disponible',
      'en': 'Online payment coming soon',
    },
    'paySoonText': {
      'fr':
          'Le paiement Mobile Money n\'est pas encore ouvert. Votre commande est enregistrée : l\'équipe vous contactera.',
      'en':
          'Mobile Money payment is not open yet. Your order is saved: the team will contact you.',
    },
    'sandboxNote': {
      'fr':
          'Mode test pawaPay (administrateurs seulement) : aucun argent réel, la commande ne sera pas marquée payée.',
      'en':
          'pawaPay test mode (administrators only): no real money, the order will not be marked paid.',
    },
    'sandboxDone': {
      'fr': 'Paiement de test réussi : il n\'est pas comptabilisé.',
      'en': 'Test payment succeeded: it is not counted.',
    },
    'paySuccess': {'fr': 'Paiement confirmé !', 'en': 'Payment confirmed!'},
    'paySuccessText': {
      'fr':
          'Commande {n} payée ({amount}). Vous la retrouvez dans Mes commandes.',
      'en': 'Order {n} paid ({amount}). You will find it in My orders.',
    },
    'payFailed': {'fr': 'Paiement non abouti', 'en': 'Payment not completed'},
    'payUnverified': {
      'fr': 'Paiement en cours de vérification',
      'en': 'Payment being verified',
    },
    'payUnverifiedHelp': {
      'fr':
          'Ne refaites pas le paiement. S\'il a été validé, il sera reconnu automatiquement. Conservez cette référence pour toute réclamation :',
      'en':
          'Do not pay again. If it was approved, it will be recognised automatically. Keep this reference for any claim:',
    },
    'tooLong': {
      'fr': 'Nous n\'avons pas encore reçu la réponse de l\'opérateur.',
      'en': 'We have not yet received the operator\'s answer.',
    },
    'tryAgain': {'fr': 'Réessayer le paiement', 'en': 'Try the payment again'},
    'back': {'fr': 'Retour', 'en': 'Back'},
    'e_phoneInvalid': {
      'fr':
          'Numéro invalide : tapez un numéro béninois à 10 chiffres commençant par 01.',
      'en':
          'Invalid number: enter a 10-digit Beninese number starting with 01.',
    },
    'e_phoneUnsupported': {
      'fr': 'Ce numéro n\'est pas un compte MTN MoMo ou Moov Money du Bénin.',
      'en': 'This number is not an MTN MoMo or Moov Money account in Benin.',
    },
    'e_tooMany': {
      'fr':
          'Trop de demandes de paiement d\'affilée. Patientez quelques minutes puis réessayez.',
      'en':
          'Too many payment requests in a row. Wait a few minutes, then try again.',
    },
    'e_alreadyPaid': {
      'fr': 'Ce paiement est déjà réglé ou n\'est plus dû.',
      'en': 'This payment is already settled or no longer due.',
    },
    'e_contextUnknown': {
      'fr':
          'Paiement introuvable. Revenez à l\'étape précédente puis réessayez.',
      'en': 'Payment not found. Go back to the previous step and try again.',
    },
    'e_unavailable': {
      'fr':
          'Le paiement Mobile Money est momentanément indisponible. Réessayez dans un instant.',
      'en':
          'Mobile Money payment is temporarily unavailable. Try again in a moment.',
    },
    'f_insufficient': {
      'fr': 'Solde insuffisant sur ce compte Mobile Money.',
      'en': 'Insufficient balance on this Mobile Money account.',
    },
    'f_notApproved': {
      'fr':
          'Le paiement n\'a pas été validé sur le téléphone (refusé ou délai dépassé).',
      'en': 'The payment was not approved on the phone (refused or timed out).',
    },
    'f_payerNotFound': {
      'fr':
          'Ce numéro n\'a pas de compte Mobile Money actif chez cet opérateur.',
      'en':
          'This number has no active Mobile Money account with this operator.',
    },
    'f_limit': {
      'fr': 'Ce compte a atteint sa limite de paiement chez l\'opérateur.',
      'en': 'This account has reached its payment limit with the operator.',
    },
    'f_other': {
      'fr': 'Le paiement n\'a pas abouti.',
      'en': 'The payment did not go through.',
    },
    'completeTitle': {
      'fr': 'Complétez votre compte',
      'en': 'Complete your account',
    },
    'completeIntro': {
      'fr': 'Ces informations sont obligatoires, comme sur le site.',
      'en': 'This information is required, as on the website.',
    },
    'lastName': {'fr': 'Nom de famille', 'en': 'Last name'},
    'firstNames': {'fr': 'Prénom(s)', 'en': 'First name(s)'},
    'save': {'fr': 'Enregistrer', 'en': 'Save'},
    'stepPhone': {
      'fr': 'Vérifiez votre numéro de téléphone',
      'en': 'Verify your phone number',
    },
    'stepPlace': {
      'fr': 'Votre ville et votre quartier',
      'en': 'Your city and district',
    },
    'city': {'fr': 'Ville', 'en': 'City'},
    'district': {'fr': 'Quartier', 'en': 'District'},
    'saved': {'fr': 'Enregistré.', 'en': 'Saved.'},
    'c_jobs': {'fr': 'Courses', 'en': 'Jobs'},
    'c_messages': {'fr': 'Messages', 'en': 'Messages'},
    'c_earnings': {'fr': 'Gains', 'en': 'Earnings'},
    'c_profile': {'fr': 'Profil', 'en': 'Profile'},
    'c_sosTitle': {
      'fr': 'Quelle urgence ? L\'équipe est prévenue tout de suite.',
      'en': 'What emergency? The team is alerted right away.',
    },
    'c_sos_sos': {'fr': 'Danger immédiat', 'en': 'Immediate danger'},
    'c_sos_accident': {'fr': 'Accident', 'en': 'Accident'},
    'c_sos_agression': {'fr': 'Agression', 'en': 'Assault'},
    'c_sos_panne': {'fr': 'Panne', 'en': 'Breakdown'},
    'c_sos_autre': {'fr': 'Autre problème', 'en': 'Other problem'},
    'c_sosSent': {
      'fr': 'Alerte envoyée à l\'équipe avec votre position.',
      'en': 'Alert sent to the team with your location.',
    },
    'c_trackTitle': {
      'fr': 'CORABEILLE : vous êtes en ligne',
      'en': 'CORABEILLE: you are online',
    },
    'c_trackText': {
      'fr': 'Votre position est partagée pour recevoir des courses.',
      'en': 'Your location is shared to receive jobs.',
    },
    'c_needLocation': {
      'fr': 'Autorisez la position pour passer en ligne.',
      'en': 'Allow location to go online.',
    },
    'c_noProfile': {
      'fr':
          'Votre profil de livreur n\'est pas encore créé : complétez-le avec l\'équipe.',
      'en':
          'Your courier profile is not created yet: complete it with the team.',
    },
    'c_notCourier': {
      'fr': 'Cet espace est réservé aux livreurs CORABEILLE.',
      'en': 'This space is for CORABEILLE couriers only.',
    },
    'c_phoneOnly': {
      'fr':
          'Pour travailler (en ligne, accepter, retrait, remise), utilisez l\'application sur votre téléphone. Ici : consultation, et vous pouvez terminer une course déjà commencée.',
      'en':
          'To work (online, accept, pickup, handover), use the app on your phone. Here: view only, and you can finish a job already started.',
    },
    'c_notActive': {
      'fr':
          'Votre compte livreur est en vérification : vous pourrez passer en ligne une fois validé.',
      'en':
          'Your courier account is being reviewed: you can go online once approved.',
    },
    'c_online': {'fr': 'En ligne', 'en': 'Online'},
    'c_offline': {'fr': 'Hors ligne', 'en': 'Offline'},
    'c_onlineHelp': {
      'fr': 'Vous recevez les courses proches.',
      'en': 'You receive nearby jobs.',
    },
    'c_offlineHelp': {
      'fr': 'Passez en ligne pour recevoir des courses.',
      'en': 'Go online to receive jobs.',
    },
    'c_positionOld': {
      'fr': 'Position trop ancienne : vérifiez que la localisation est active.',
      'en': 'Location too old: check that location is on.',
    },
    'c_active': {'fr': 'Mes courses en cours', 'en': 'My current jobs'},
    'c_offers': {'fr': 'Courses proposées', 'en': 'Offered jobs'},
    'c_offersOffline': {
      'fr':
          'Les courses proposées apparaissent quand vous êtes en ligne sur votre téléphone.',
      'en': 'Offered jobs appear when you are online on your phone.',
    },
    'c_noOffers': {
      'fr': 'Aucune course pour le moment près de vous.',
      'en': 'No job near you for now.',
    },
    'c_offerLine': {
      'fr': 'Retrait à {pickup} km · trajet {trip} km',
      'en': 'Pickup {pickup} km away · trip {trip} km',
    },
    'c_accept': {'fr': 'Accepter', 'en': 'Accept'},
    'c_stepPickup': {'fr': 'À récupérer', 'en': 'To pick up'},
    'c_stepDeliver': {'fr': 'À livrer', 'en': 'To deliver'},
    'c_from': {'fr': 'Retrait', 'en': 'Pickup'},
    'c_to': {'fr': 'Livraison', 'en': 'Delivery'},
    'c_balanceDue': {
      'fr': 'Reste à encaisser à la remise : {amount}',
      'en': 'Balance to collect at handover: {amount}',
    },
    'c_navigate': {'fr': 'Itinéraire', 'en': 'Directions'},
    'c_call': {'fr': 'Appeler', 'en': 'Call'},
    'c_pickup': {'fr': 'Récupéré', 'en': 'Picked up'},
    'c_deliver': {'fr': 'Livré', 'en': 'Delivered'},
    'c_release': {'fr': 'Rendre la course', 'en': 'Release the job'},
    'c_pickupCode': {'fr': 'Code de retrait', 'en': 'Pickup code'},
    'c_deliveryCode': {'fr': 'Code de livraison', 'en': 'Delivery code'},
    'c_pickupHelp': {
      'fr': 'Code à 6 chiffres donné au point de retrait.',
      'en': '6-digit code given at the pickup point.',
    },
    'c_deliveryHelp': {
      'fr': 'Code à 6 chiffres donné par le client.',
      'en': '6-digit code given by the customer.',
    },
    'c_noMessages': {
      'fr': 'Aucun message. Écrivez à l\'équipe CORABEILLE ici.',
      'en': 'No messages. Write to the CORABEILLE team here.',
    },
    'c_writeTeam': {'fr': 'Écrire à l\'équipe…', 'en': 'Write to the team…'},
    'c_send': {'fr': 'Envoyer', 'en': 'Send'},
    'c_earned': {'fr': 'Gagné', 'en': 'Earned'},
    'c_paid': {'fr': 'Versé', 'en': 'Paid'},
    'c_balance': {'fr': 'Solde', 'en': 'Balance'},
    'c_vehicle': {'fr': 'Véhicule', 'en': 'Vehicle'},
    'c_status': {'fr': 'Statut', 'en': 'Status'},
    'c_capacity': {'fr': 'Charge maximale', 'en': 'Max load'},
    'c_profileWeb': {
      'fr':
          'Photo, pièces, rythme et statistiques : arrivent dans la prochaine version de l\'application.',
      'en':
          'Photo, documents, schedule and statistics: arriving in the next app version.',
    },
    'openSpace': {'fr': 'Ouvrir', 'en': 'Open'},
    'myCart': {'fr': 'Mon panier', 'en': 'My cart'},
    'myAccount': {'fr': 'Mon compte', 'en': 'My account'},
    'd_deviceOn': {
      'fr': "(Déjà actif sur votre appareil.)",
      'en': "(Already on in your device.)",
    },
    'd_deviceNow': {
      'fr': "Réglages de votre appareil",
      'en': "Your device settings",
    },
    'd_deviceNowHelp': {
      'fr':
          "L'application les suit toujours ; les réglages ci-dessous ne peuvent que les renforcer.",
      'en':
          "The app always follows them; the settings below can only strengthen them.",
    },
    'd_factText': {'fr': "Texte à {n} %", 'en': "Text at {n}%"},
    'd_factDark': {'fr': "Mode sombre", 'en': "Dark mode"},
    'd_factLight': {'fr': "Mode clair", 'en': "Light mode"},
    'd_factBold': {'fr': "Texte en gras", 'en': "Bold text"},
    'd_factContrast': {'fr': "Contraste élevé", 'en': "High contrast"},
    'd_factMotion': {'fr': "Animations réduites", 'en': "Reduced motion"},
    'd_factReader': {'fr': "Lecteur d'écran", 'en': "Screen reader"},
    'd_textSizeHelp': {
      'fr': "En plus de la taille choisie sur l'appareil, jusqu'à 200 %.",
      'en': "On top of the device size, up to 200%.",
    },
    'd_font': {'fr': "Police", 'en': "Font"},
    'd_fontHelp': {
      'fr': "Choisissez la police la plus confortable pour vous.",
      'en': "Choose the font that is most comfortable for you.",
    },
    'd_fontBrand': {'fr': "CORABEILLE", 'en': "CORABEILLE"},
    'd_fontBrandHelp': {
      'fr': "Les polices de la marque (Playfair Display et Inter).",
      'en': "The brand fonts (Playfair Display and Inter).",
    },
    'd_fontReadable': {'fr': "Très lisible", 'en': "Highly legible"},
    'd_fontReadableHelp': {
      'fr':
          "Atkinson Hyperlegible, conçue pour la basse vision : lettres faciles à distinguer.",
      'en':
          "Atkinson Hyperlegible, designed for low vision: easy-to-tell letters.",
    },
    'd_fontDevice': {'fr': "Police de l'appareil", 'en': "Device font"},
    'd_fontDeviceHelp': {
      'fr': "La police du système de votre téléphone ou ordinateur.",
      'en': "The system font of your phone or computer.",
    },
    'd_bold': {'fr': "Texte en gras", 'en': "Bold text"},
    'd_boldHelp': {
      'fr': "Tous les textes plus épais.",
      'en': "All text thicker.",
    },
    'd_spacing': {'fr': "Texte espacé", 'en': "Spaced text"},
    'd_spacingHelp': {
      'fr': "Lettres et lignes plus espacées (lecture facilitée, dyslexie).",
      'en': "More space between letters and lines (easier reading, dyslexia).",
    },
    'd_seeing': {'fr': "Couleurs et mouvement", 'en': "Colours and motion"},
    'd_grayscale': {'fr': "Niveaux de gris", 'en': "Grayscale"},
    'd_grayscaleHelp': {
      'fr':
          "Affiche tout en gris (fatigue visuelle, distinction des couleurs).",
      'en': "Shows everything in grey (eye strain, colour vision).",
    },
    'd_underlineHelp': {
      'fr': "Les liens et boutons texte sont soulignés.",
      'en': "Links and text buttons are underlined.",
    },
    'd_touch': {'fr': "Toucher et repères", 'en': "Touch and cues"},
    'd_compact': {'fr': "Serré", 'en': "Compact"},
    'd_comfortable': {'fr': "Aéré", 'en': "Roomy"},
    'd_bigTargets': {
      'fr': "Grandes zones de toucher",
      'en': "Large touch targets",
    },
    'd_bigTargetsHelp': {
      'fr': "Boutons et lignes plus grands, plus faciles à toucher.",
      'en': "Bigger buttons and rows, easier to tap.",
    },
    'd_focus': {
      'fr': "Contour de sélection très visible",
      'en': "Very visible focus outline",
    },
    'd_focusHelp': {
      'fr': "Pour le clavier, une télécommande ou un contacteur.",
      'en': "For keyboard, remote or switch access.",
    },
    'd_haptics': {'fr': "Vibration au toucher", 'en': "Vibration on touch"},
    'd_hapticsHelp': {
      'fr': "Une légère vibration confirme le changement d'onglet.",
      'en': "A light vibration confirms tab changes.",
    },
    'd_bubble': {'fr': "Bulle abeille", 'en': "Bee bubble"},
    'd_bubbleHelp': {
      'fr': "Bulle flottante : Urgence abeilles et accès rapide.",
      'en': "Floating bubble: bee emergency and quick access.",
    },
    'd_dataTitle': {'fr': "Données mobiles", 'en': "Mobile data"},
    'd_syncNote': {
      'fr':
          "Connecté, vos réglages vous suivent : sur le site, l'application installée et cette application.",
      'en':
          "When signed in, your settings follow you: on the website, the installed app and this app.",
    },
    'd_previewTitle': {'fr': "Miel de forêt", 'en': "Forest honey"},
    'd_previewBody': {
      'fr':
          "Récolté à Abomey-Calavi, filtré à froid et conditionné par CORABEILLE.",
      'en':
          "Harvested in Abomey-Calavi, cold-filtered and packed by CORABEILLE.",
    },
    'd_previewButton': {'fr': "Ajouter au panier", 'en': "Add to cart"},
    'd_previewLink': {'fr': "Voir le détail", 'en': "See details"},
    'helloName': {'fr': 'Bonjour {name} 👋', 'en': 'Hello {name} 👋'},
    // Autorisations (guide d'ouverture, 08/12/2026)
    'p_title': {
      'fr': 'Votre appareil, au service de CORABEILLE',
      'en': 'Your device, working for you',
    },
    'p_intro': {
      'fr':
          "Autorisez ce qui vous sert. Vous pourrez changer d'avis à tout moment dans les réglages du téléphone.",
      'en':
          'Allow what is useful to you. You can change your mind anytime in the phone settings.',
    },
    'p_notif': {'fr': 'Notifications', 'en': 'Notifications'},
    'p_notifWhy': {
      'fr':
          'Suivi de commande, directs qui commencent, réponses à vos alertes.',
      'en': 'Order tracking, lives starting, replies to your alerts.',
    },
    'p_location': {'fr': 'Position', 'en': 'Location'},
    'p_locationWhy': {
      'fr': "Livraison à la bonne adresse et signalement précis d'un essaim.",
      'en': 'Delivery to the right address and precise swarm reports.',
    },
    'p_micro': {'fr': 'Micro', 'en': 'Microphone'},
    'p_microWhy': {
      'fr': 'Dicter vos recherches et vos messages.',
      'en': 'Dictate your searches and messages.',
    },
    'p_camera': {'fr': 'Caméra', 'en': 'Camera'},
    'p_cameraWhy': {
      'fr': "Scanner les QR codes CORABEILLE, photographier un essaim.",
      'en': 'Scan CORABEILLE QR codes, photograph a swarm.',
    },
    'p_photos': {'fr': 'Photos et fichiers', 'en': 'Photos and files'},
    'p_photosWhy': {
      'fr': 'Joindre une photo à un signalement ou à votre profil.',
      'en': 'Attach a photo to a report or to your profile.',
    },
    'p_allow': {'fr': 'Autoriser', 'en': 'Allow'},
    'p_allowAll': {'fr': 'Tout autoriser', 'en': 'Allow all'},
    'p_later': {
      'fr':
          "Rien n'est obligatoire : l'application vous le redemandera au moment utile.",
      'en': 'Nothing is required: the app will ask again when it is useful.',
    },
    // Urgence abeilles et bulle (08/12/2026)
    'beeEmergency': {'fr': 'Urgence abeilles', 'en': 'Bee emergency'},
    'bubbleLabel': {
      'fr': 'Bulle abeille : urgence et accès rapide',
      'en': 'Bee bubble: emergency and quick access',
    },
    'bubbleSearch': {
      'fr': 'Rechercher dans la boutique',
      'en': 'Search the shop',
    },
    'bubbleHide': {
      'fr': "Masquer la bulle (elle revient à la prochaine ouverture)",
      'en': 'Hide the bubble (it comes back next time)',
    },
    'b_safetyFirst': {'fr': "La sécurité d'abord", 'en': 'Safety first'},
    'b_firefighters': {'fr': 'Pompiers', 'en': 'Firefighters'},
    'b_police': {'fr': 'Police', 'en': 'Police'},
    'b_callTeam': {
      'fr': "Appeler l'équipe CORABEILLE",
      'en': 'Call the CORABEILLE team',
    },
    'b_closed': {
      'fr':
          "Le signalement en ligne est fermé pour le moment : appelez les secours ci-dessus si quelqu'un est en danger, ou appelez CORABEILLE ou écrivez sur WhatsApp avec les boutons ci-dessus.",
      'en':
          'Online reporting is closed for now: call the emergency numbers above if someone is in danger, or call CORABEILLE or write on WhatsApp with the buttons above.',
    },
    'b_report': {'fr': 'Signaler des abeilles', 'en': 'Report bees'},
    'b_swarm': {'fr': 'Essaim', 'en': 'Swarm'},
    'b_attack': {'fr': 'Attaque', 'en': 'Attack'},
    'b_building': {'fr': 'Dans un bâtiment', 'en': 'In a building'},
    'b_other': {'fr': 'Autre', 'en': 'Other'},
    'b_danger': {'fr': "Quelqu'un est en danger", 'en': 'Someone is in danger'},
    'b_dangerHint': {
      'fr':
          "Piqûres, personne bloquée ou fragile : l'équipe part sans attendre.",
      'en':
          'Stings, someone trapped or vulnerable: the team leaves right away.',
    },
    'b_placeKind': {'fr': 'Le lieu est', 'en': 'The place is'},
    'b_public': {'fr': 'Public', 'en': 'Public'},
    'b_private': {'fr': 'Privé', 'en': 'Private'},
    'b_unknown': {'fr': 'Je ne sais pas', 'en': "I don't know"},
    'b_locate': {'fr': 'Utiliser ma position', 'en': 'Use my location'},
    'b_located': {'fr': 'Position ajoutée', 'en': 'Location added'},
    'b_city': {'fr': 'Ville', 'en': 'City'},
    'b_district': {'fr': 'Quartier', 'en': 'District'},
    'b_address': {'fr': 'Adresse ou repère', 'en': 'Address or landmark'},
    'b_description': {'fr': 'Ce que vous voyez', 'en': 'What you see'},
    'b_name': {'fr': 'Votre nom (facultatif)', 'en': 'Your name (optional)'},
    'b_needPlace': {
      'fr': 'Indiquez le lieu : position, ville ou adresse.',
      'en': 'Give the place: location, city or address.',
    },
    'b_send': {'fr': 'Envoyer le signalement', 'en': 'Send the report'},
    'b_sent': {'fr': 'Signalement {code} reçu', 'en': 'Report {code} received'},
    'b_status': {'fr': 'État', 'en': 'Status'},
    'b_codeNeeded': {
      'fr':
          'Confirmez votre numéro avec le code à 6 chiffres reçu par WhatsApp ou SMS.',
      'en':
          'Confirm your number with the 6-digit code received by WhatsApp or SMS.',
    },
    'b_resend': {'fr': 'Renvoyer le code', 'en': 'Resend the code'},
    'b_price': {'fr': 'Prix', 'en': 'Price'},
    'b_accept': {'fr': "J'accepte les conditions", 'en': 'I accept the terms'},
    'b_payIntro': {
      'fr':
          'Lieu privé : payez par Mobile Money (MTN ou Moov), puis validez sur votre téléphone.',
      'en':
          'Private place: pay with Mobile Money (MTN or Moov), then approve on your phone.',
    },
    'b_payPhone': {'fr': 'Numéro Mobile Money', 'en': 'Mobile Money number'},
    'b_pay': {'fr': 'Payer', 'en': 'Pay'},
    'bs_recu': {'fr': 'reçu', 'en': 'received'},
    'bs_conditions': {'fr': 'conditions à accepter', 'en': 'terms to accept'},
    'bs_paiement': {'fr': 'paiement attendu', 'en': 'payment expected'},
    'bs_a_assigner': {
      'fr': "recherche d'un apiculteur",
      'en': 'finding a beekeeper',
    },
    'bs_assigne': {'fr': 'apiculteur désigné', 'en': 'beekeeper assigned'},
    'bs_en_route': {'fr': 'en route', 'en': 'on the way'},
    'bs_sur_place': {'fr': 'sur place', 'en': 'on site'},
    'bs_termine': {'fr': 'terminé', 'en': 'done'},
    'bs_annule': {'fr': 'annulé', 'en': 'cancelled'},
    'bs_faux': {'fr': 'fausse alerte', 'en': 'false alarm'},
    // Connexion et création de compte (08/12/2026)
    'changeNumber': {'fr': 'Changer de numéro', 'en': 'Change number'},
    'passwordRule': {
      'fr': '8 caractères au moins, avec lettres et chiffres.',
      'en': 'At least 8 characters, with letters and numbers.',
    },
    'showPassword': {'fr': 'Afficher le mot de passe', 'en': 'Show password'},
    'hidePassword': {'fr': 'Masquer le mot de passe', 'en': 'Hide password'},
    'createAccount': {'fr': 'Créer un compte', 'en': 'Create an account'},
    'signupIntro': {
      'fr': 'Un seul compte pour le site et l\'application.',
      'en': 'One account for the website and the app.',
    },
    'haveAccount': {'fr': "J'ai un compte", 'en': 'I have an account'},
    'newAccount': {'fr': 'Nouveau compte', 'en': 'New account'},
    'confirmEmailSent': {
      'fr':
          'Compte créé : ouvrez le lien reçu par e-mail pour le confirmer, puis connectez-vous.',
      'en':
          'Account created: open the link received by email to confirm it, then sign in.',
    },
    'forgotPassword': {'fr': 'Mot de passe oublié ?', 'en': 'Forgot password?'},
    'resetSent': {
      'fr':
          'Si un compte existe, un lien pour choisir un nouveau mot de passe vient d\'être envoyé.',
      'en':
          'If an account exists, a link to choose a new password has just been sent.',
    },
    'continueGoogle': {
      'fr': 'Continuer avec Google',
      'en': 'Continue with Google',
    },
    'or': {'fr': 'ou', 'en': 'or'},
    // Bienvenue et guide (première ouverture ; « Revoir le guide » dans À propos).
    'w1Title': {
      'fr': 'Bienvenue chez CORABEILLE',
      'en': 'Welcome to CORABEILLE',
    },
    'w1Text': {
      'fr':
          "L'entreprise béninoise qui valorise le miel et les produits de la ruche, dans le respect des abeilles et de la nature.",
      'en':
          'The Beninese company that brings out the best of honey and hive products, with respect for bees and nature.',
    },
    'w2Title': {'fr': 'Le fil', 'en': 'The feed'},
    'w2Text': {
      'fr':
          "Actualités, nouveaux produits, formations et événements : tout ce qui se passe chez CORABEILLE, au même endroit.",
      'en':
          "News, new products, trainings and events: everything happening at CORABEILLE, in one place.",
    },
    'w3Title': {
      'fr': 'Commander en quelques gestes',
      'en': 'Order in a few taps',
    },
    'w3Text': {
      'fr':
          "Choisissez dans la Boutique, ajoutez au Panier, puis payez par Mobile Money : vous validez le paiement sur votre téléphone.",
      'en':
          'Pick from the Shop, add to the Cart, then pay with Mobile Money: you approve the payment on your phone.',
    },
    'w4Title': {'fr': 'Directs et formations', 'en': 'Lives and trainings'},
    'w4Text': {
      'fr':
          "Suivez les directs et les formations en apiculture depuis l'onglet Directs.",
      'en': 'Follow live sessions and beekeeping trainings from the Lives tab.',
    },
    'w5Title': {'fr': 'Votre espace', 'en': 'Your space'},
    'w5Text': {
      'fr':
          "Dans Moi : connexion par code reçu sur votre téléphone, vos commandes et leur suivi, et le verrouillage par empreinte si vous le souhaitez.",
      'en':
          'In Me: sign in with a code sent to your phone, your orders and their tracking, and fingerprint lock if you wish.',
    },
    'w6Title': {'fr': 'Toujours à jour', 'en': 'Always up to date'},
    'w6Text': {
      'fr':
          "Dès qu'une nouvelle version sort, un bandeau doré vous propose « Mettre à jour ». Vous pouvez aussi vérifier dans À propos.",
      'en':
          'As soon as a new version is out, a gold banner offers “Update”. You can also check in About.',
    },
    'skip': {'fr': 'Passer', 'en': 'Skip'},
    'next': {'fr': 'Suivant', 'en': 'Next'},
    'start': {'fr': 'Commencer', 'en': 'Get started'},
    'replayWelcome': {
      'fr': 'Revoir le guide de bienvenue',
      'en': 'Replay the welcome guide',
    },
    // Mises à jour
    'checkUpdate': {
      'fr': 'Rechercher une mise à jour',
      'en': 'Check for updates',
    },
    'upToDate': {
      'fr': "L'application est à jour.",
      'en': 'The app is up to date.',
    },
    'updateAvailable': {
      'fr': 'Nouvelle version {v} disponible',
      'en': 'New version {v} available',
    },
    'updateNow': {'fr': 'Mettre à jour', 'en': 'Update'},
    'later': {'fr': 'Plus tard', 'en': 'Later'},
    'updateHint': {
      'fr':
          "Le fichier officiel se télécharge : ouvrez-le pour installer la nouvelle version par-dessus l'ancienne. Vos données sont gardées.",
      'en':
          'The official file is downloading: open it to install the new version over the old one. Your data is kept.',
    },
    'updateFailed': {
      'fr': 'Vérification impossible pour le moment. Réessayez plus tard.',
      'en': 'Unable to check right now. Try again later.',
    },
    'updateOpenFailed': {
      'fr': "Le téléchargement n'a pas pu s'ouvrir.",
      'en': 'The download could not be opened.',
    },
    'updateStore': {
      'fr': "Sur iPhone et iPad, les mises à jour passeront par l'App Store.",
      'en': 'On iPhone and iPad, updates will come through the App Store.',
    },
    'd_title': {
      'fr': 'Affichage et accessibilité',
      'en': 'Display and accessibility',
    },
    'd_theme': {'fr': 'Thème', 'en': 'Theme'},
    'd_system': {'fr': 'Appareil', 'en': 'Device'},
    'd_light': {'fr': 'Clair', 'en': 'Light'},
    'd_dark': {'fr': 'Sombre', 'en': 'Dark'},
    'd_textSize': {'fr': 'Taille du texte', 'en': 'Text size'},
    'd_small': {'fr': 'Petit', 'en': 'Small'},
    'd_normal': {'fr': 'Normal', 'en': 'Normal'},
    'd_large': {'fr': 'Grand', 'en': 'Large'},
    'd_xlarge': {'fr': 'Très grand', 'en': 'Extra large'},
    'd_preview': {
      'fr': 'Aperçu : le miel de CORABEILLE est récolté au Bénin.',
      'en': 'Preview: CORABEILLE honey is harvested in Benin.',
    },
    'd_access': {'fr': 'Accessibilité', 'en': 'Accessibility'},
    'd_contrast': {'fr': 'Contraste renforcé', 'en': 'Higher contrast'},
    'd_contrastHelp': {
      'fr': 'Bords et textes secondaires plus marqués.',
      'en': 'Stronger borders and secondary text.',
    },
    'd_motion': {'fr': 'Réduire les animations', 'en': 'Reduce motion'},
    'd_motionHelp': {
      'fr': 'Pas de mouvement ni de défilement automatique.',
      'en': 'No movement or automatic scrolling.',
    },
    'd_underline': {'fr': 'Souligner les liens', 'en': 'Underline links'},
    'd_saver': {'fr': 'Économie de données', 'en': 'Data saver'},
    'd_saverHelp': {
      'fr': 'Les images ne se chargent qu\'au toucher.',
      'en': 'Images load only when tapped.',
    },
    'd_showImage': {'fr': 'Afficher l\'image', 'en': 'Show the image'},
    'd_language': {'fr': 'Langue', 'en': 'Language'},
    'd_langDevice': {'fr': 'Celle de l\'appareil', 'en': 'Device language'},
    'd_device': {'fr': 'Appareil', 'en': 'Device'},
    'd_permissions': {
      'fr': 'Autorisations de l\'appareil',
      'en': 'Device permissions',
    },
    'd_permissionsHelp': {
      'fr':
          'Notifications, position, caméra, photos, micro : ouvrir les réglages du système.',
      'en':
          'Notifications, location, camera, photos, microphone: open the system settings.',
    },
    'd_reset': {
      'fr': 'Revenir aux réglages par défaut',
      'en': 'Back to default settings',
    },
    'c_fail': {'fr': 'Échec de livraison', 'en': 'Delivery failed'},
    'c_failTitle': {'fr': 'Signaler un échec', 'en': 'Report a failure'},
    'c_failReason': {
      'fr': 'Motif (client absent, adresse introuvable…)',
      'en': 'Reason (customer absent, address not found…)',
    },
    'c_failPhoto': {
      'fr': 'Prendre la photo de preuve',
      'en': 'Take the proof photo',
    },
    'c_failPhotoOk': {'fr': 'Photo prise', 'en': 'Photo taken'},
    'c_failPhotoHelp': {
      'fr': 'Photo obligatoire : elle est vue par l\'équipe et par le client.',
      'en': 'Photo required: it is seen by the team and the customer.',
    },
    'c_failSend': {'fr': 'Signaler l\'échec', 'en': 'Report the failure'},
  };

  bool has(String key) => _t.containsKey(key);

  String t(String key, [Map<String, String> vars = const {}]) {
    var out = _t[key]?[lang] ?? _t[key]?['fr'] ?? key;
    vars.forEach((k, v) => out = out.replaceAll('{$k}', v));
    return out;
  }
}
