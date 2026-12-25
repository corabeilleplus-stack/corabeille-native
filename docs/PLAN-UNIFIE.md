# Plan unifié des sessions A et B (14/12/2026)

Demande du propriétaire (14/12/2026) : reprendre tout ce que la session B a commencé sans finir,
l'ajouter à la liste de la session A pour que les travaux soient uniformes, finir les tâches en
cours, **puis** fixer ensemble les règles d'affichage par type d'appareil et d'interface.

Sources : `docs/PASSATION.md` (lots 57 à 67), `docs/PARITE-NATIF.md` (relevé automatique des
fonctions du site encore absentes de l'application). Une rubrique est terminée avant la suivante ;
chaque lot est publié, testé et noté dans la passation.

## 1. Fait (rappel)

Studio (97 %), Diffusion (95 %), Annonces et pages du site (100 %), Diagnostics (100 %), CRM,
Mes directs ; session B : urgences (partie équipe), boîtes de réception (partie principale),
producteurs (dossiers, produits, relevés), livraisons et livreurs, remboursements, factures e-MCF,
contre-signatures, NFC des pots et cartes, fichiers et preuves (C, D), médias de l'équipe (B),
télévision, appels selon l'appareil, direct avec la caméra (moteurs natifs), règles d'accord.

## 2. À finir — parité avec le site (ordre de travail)

| Lot | Rubrique | Déjà natif | Ce qui manque (site → application) | Origine |
|---|---|---|---|---|
| 1 ✅ 0.70.0 | Événements | fait | billetterie, paiement et contrôle des entrées, QR d'entrée, réglages d'entrée, suppression, traductions | relevé |
| 2 ✅ 0.72.0 | Urgences abeilles | fait en 0.71.0 et 0.72.0 (factures PDF publiques et privées) | reste : contre-signatures et virements avec le lot 7 | B (lot 62, 63) |
| 3 ✅ 0.81.1 | Producteurs | fait (0.73.0 → 0.81.1) | reste : contre-signatures et virements avec le lot 7 | B (lot 62) |
| 4 | Boîtes de réception | 46 % | réponses types, catégories, transfert, historique d'une personne, réglages | B (lot 62) |
| 5 | Préparation et réception | 57 % | collectes au dépôt, liste de prélèvement, lots, contrôle qualité à la réception avec photos | B (lots 63, 64) |
| 6 | Boutique, formations, blog | 40–50 % | variantes, avis, attestations, traductions, suppression | relevé |
| 7 | Commandes, flotte, finances | 62–76 % | équipe d'une commande, export, notes, causes d'annulation, notes des livreurs, réglages SOS | relevé |
| 8 | Espace membre | — | photos des ruchers et des prêts, preuves des services vendus, formulaire de contact avec pièces jointes | B (lot 63) |
| 9 | Réglages et intégrations | 35–64 % | comptes des utilisateurs, demandes de changement de nom, IA, échanges API, offres, services, partenaires, images IA, statistiques | relevé |
| 10 | Mon profil (équipe) | 27 % | clés d'accès (passkeys), sessions ouvertes, codes de secours, liaison d'appareil | relevé — module natif à choisir |

## 3. À décider ou à essayer (pas de la parité)

- Direct avec la caméra : essai sur un vrai téléphone avant de compter dessus (B, lot 57) ;
  iPhone et Mac non essayés (pas de Mac ici).
- Partage d'écran pendant un direct : aucun moteur ne l'offre encore en Dart (module natif).
- NFC sur iPhone : droit « NFC Tag Reading » à ajouter au profil Apple (compte développeur).
- Télévision : boutiques Samsung, LG, Hisense ; Apple TV et Roku plus tard.
- Caisse de boutique et portefeuille (points, avoirs, gains) : nouveaux projets, absents du site
  aussi ; à cadrer avec le propriétaire (portefeuille d'argent seulement avec un partenaire agréé
  BCEAO et l'avis du juriste).

## 4. Ensuite — règles d'affichage par appareil et interface

À fixer avec le propriétaire une fois les lots finis, à partir de l'existant :
`lib/core/capabilities.dart` (ce que chaque appareil sait faire), contrôle permanent
`test/audit/audit_ecrans_test.dart` (38 routes × 6 rôles × 4 appareils), composants
`lib/ui/dashboard.dart` (cartes, grilles, listes groupées adaptatives). Points à trancher :
gabarit par appareil (téléphone, tablette, ordinateur, télévision, montre), navigation (barre du
bas, barre latérale, panneaux), densité et taille des boutons, nombre de colonnes, place des
actions principales, écrans remplis de vraies données sur de vrais appareils.

> Suivi d’ensemble (site, base, application native) et lots natifs N1 à N7 depuis le 23/12/2026 : `corabeille-community-hub/docs/SUIVI-DEVELOPPEMENT.md`.
