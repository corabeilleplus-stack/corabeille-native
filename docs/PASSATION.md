# Passation de l'application native

## Lot 1 — socle, visiteur et membre (session B, 04/12/2026)

Décisions du propriétaire (04/12/2026) :

- même fonctionnement que l'application web installée, pour chaque profil ;
- pont unique vers le serveur ;
- premier profil : visiteur et membre ;
- toutes les ressources utiles de l'appareil ;
- tout le back-office comme sur le web ;
- modules approuvés : supabase_flutter, flutter_secure_storage, local_auth, go_router,
  cached_network_image, drift, connectivity_plus, url_launcher, share_plus, mobile_scanner,
  geolocator, intl. Le module `sqlite3_flutter_libs` a été retiré : il est périmé, et drift
  utilise sqlite3 v3, qui intègre SQLite.

Architecture : voir `docs/natif/ARCHITECTURE-PROFILS.md` et `docs/api/APPLICATION-NATIVE.md`
dans le dépôt du site.

| Fichier | Rôle |
|---|---|
| `lib/api.dart` | serveur : vitrine, catalogue, fiche, moi, commandes, **pont** `fn(nom, données)`, table des messages |
| `lib/core/auth.dart` | connexion Supabase : session dans le coffre sécurisé (repli en mémoire si le coffre refuse), code par téléphone, e-mail et mot de passe, verrou par empreinte ou visage |
| `lib/core/messages.dart` | messages du serveur traduits avec la même table que le site |
| `lib/core/cart.dart` | panier ; le serveur recalcule toujours le montant |
| `lib/main.dart` | onglets Fil, Boutique, Directs, Panier, Moi (comme le web) ; rail sur grand écran ; verrou |
| `lib/screens/*` | fil, catalogue avec recherche, fiches, panier, connexion, Moi, commandes |

Les textes sont en français et en anglais dans `lib/strings.dart`, et la langue suit celle de
l'appareil. Tests : `test/widget_test.dart`, avec un serveur et une connexion simulés.

Réglages des systèmes :

- Android : `FlutterFragmentActivity` (nécessaire à l'empreinte).
- iPhone : `NSFaceIDUsageDescription`.
- Linux : compilation avec `libsecret-1-dev` et `libjsoncpp-dev` (coffre du système).

## Lot 2 — caisse, paiement Mobile Money, compte obligatoire (session B, 05/12/2026) — version 0.4.0

- `lib/screens/checkout_screen.dart` : même circuit que la caisse du site, par le pont.
  1. `publicSalesSettings` : livraison ou retrait, zones, distance.
  2. `securePayment` « prepare » : le serveur crée la commande et calcule le montant.
  3. `pawapayInfo`, puis `pawapayStart`.
  4. `pawapayStatus` toutes les 4 s, pendant 4 min au plus.
  5. `securePayment` « confirm » : seul le serveur déclare la commande payée.

  L'attente reste indéterminée. Une référence obtenue n'est jamais suivie d'un nouveau
  « Payer ». Le mode test n'est montré qu'aux administrateurs, comme sur le site.
- `lib/screens/complete_account_screen.dart` : nom (`accountName`), téléphone vérifié
  (`accountSendCode` puis `accountPhoneConfirm`), ville et quartier (`accountPlace`). Un compte
  incomplet ne voit que ces étapes dans « Moi », et la caisse le refuse.
- Position (livraison à la distance) : autorisations Android, iPhone et Mac ajoutées.
- Tests : `test/checkout_test.dart`, parcours complet avec un serveur simulé.

### Suite

- **Ensuite** :
  - écran obligatoire du compte ;
  - espace membre complet (14 rubriques) ;
  - urgence abeilles native ;
  - notifications FCM et APNs (serveur à compléter, et projet Firebase du propriétaire) ;
  - hors ligne avec drift.
- **Puis les autres profils** : livreur, producteur, terrain, équipe.
