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

## Lot 3 — espace livreur (session B, 05/12/2026) — version 0.5.0

Règle du propriétaire (05/12/2026) : chaque profil travaille sur les appareils prévus pour lui.

- **Livreur** : il travaille seulement dans l'application native d'un téléphone (en ligne,
  accepter, retrait, remise). Ailleurs, c'est de la consultation, et il peut seulement terminer
  une course déjà commencée.
- **Terrain** : missions seulement sur le téléphone natif.
- **Producteur** : téléphone ou tablette natif pour les colis et le stock ; ordinateur pour gérer.
- **Équipe** : ordinateur (site ou natif) et téléphone natif ; montre pour les alertes.
- **Visiteur et membre** : partout.
- **TV** : directs et formations.
- **Android Auto** : livreur seulement.
- **Contrôle serveur** : attestation de l'appareil (Play Integrity, App Attest), avec un contrôle
  signé en attendant.

Ce qui est livré :

- `lib/core/device.dart` : forme de l'appareil (téléphone, tablette, ordinateur, TV, montre).
- `lib/core/tracking.dart` : position en ligne, 10 s ou 30 m en course, 30 s ou 100 m sinon
  (comme le site). Le suivi continue en arrière-plan (notification sur Android, mode position sur
  iPhone). La position ne bloque jamais une action : 8 s au plus, puis l'action part sans.
- `lib/screens/courier_space.dart` : onglets Courses, Messages, Gains et Profil, plus SOS, par les
  fonctions du site :
  - courses : `courierJobs` (toutes les 20 s, vibration quand une nouvelle course arrive),
    `courierPresence`, `courierAction` (accepter, retrait et remise avec code, rendre) ;
  - messages : `courierTeamRead` et `courierTeamPost` ;
  - gains : `courierEarnings` ;
  - profil : `courierMyProfile` ;
  - SOS : `courierRaiseAlert`.

  Itinéraire dans l'application de cartes, appel du client.
- Test `test/courier_test.dart` : sur un ordinateur, pas de mise en ligne, mais la course
  commencée peut être livrée.

Restent pour le livreur :

- photo, pièces, rythme, statistiques, historique ;
- collectes chez le producteur ;
- QR de paiement à la porte ;
- échec avec photo de preuve (le module photo est à approuver) ;
- sonnerie complète téléphone fermé (notifications FCM, projet Firebase du propriétaire) ;
- Android Auto.

### Suite

- **Ensuite** :
  - écran obligatoire du compte ;
  - espace membre complet (14 rubriques) ;
  - urgence abeilles native ;
  - notifications FCM et APNs (serveur à compléter, et projet Firebase du propriétaire) ;
  - hors ligne avec drift.
- **Puis les autres profils** : livreur, producteur, terrain, équipe.

## Lot 4 — mises à jour, guide de bienvenue, coffre Linux (session A, 08/12/2026) — version 0.6.0

Demande du propriétaire (04/12/2026) : « bouton mise à jour dès qu'une nouvelle version est
sortie », « écran de bienvenue, d'instruction et guide ».

- `lib/core/updates.dart` : vérifie `/api/application` à l'ouverture, au retour dans
  l'application et toutes les 6 h ; bandeau doré « Nouvelle version X disponible — Mettre à
  jour » (`lib/ui/update_banner.dart`) au-dessus des onglets ; « Mettre à jour » ouvre le fichier
  officiel signé de la plateforme (`/api/application/<plateforme>`). À propos : « Rechercher une
  mise à jour ». iPhone/iPad : par l'App Store (message affiché). `kAppVersion` vit ici
  (`--dart-define=APP_VERSION` posé par la compilation).
- `lib/screens/welcome_screen.dart` : six vues à la première ouverture (bienvenue, fil, commander
  et payer par Mobile Money, directs et formations, espace Moi, mises à jour) ; « Passer » ;
  « Revoir le guide de bienvenue » dans À propos. Vu ou non : `lib/core/welcome.dart` (coffre sur
  téléphone, petit fichier dans le dossier de l'application sur ordinateur).
- `lib/core/vault.dart` : sous Linux sans service de secrets, le module du coffre lève une
  erreur C++ qui ARRÊTAIT l'application au lancement (constaté en 0.5.0). Le coffre n'est
  maintenant utilisé que si `org.freedesktop.secrets` existe sur le bus ; sinon la session reste
  en mémoire comme prévu par `SecureSessionStorage`.
- Tests : `test/updates_test.dart`.

## Lot 5 — connexion et création de compte (session A, 08/12/2026) — version 0.7.0

Constat du propriétaire : « captcha protection: request disallowed (no captcha_token found) »
sur toutes les connexions. Supabase exige Turnstile (navigateur seulement) pour l'envoi de code,
le mot de passe, l'inscription et le mot de passe oublié. Avec l'accord écrit du propriétaire
(08/12/2026), ces quatre gestes passent par le serveur : `/api/app/v1/auth/<code|connexion|
inscription|oubli>` (dépôt du site, `src/lib/app-auth.server.ts`, limites par appareil et par
numéro ou e-mail). La session revient à l'application, qui la pose avec `setSession`.

- `lib/core/auth.dart` : `sendPhoneCode(signup, nom, prénoms)`, `signUpWithEmail`,
  `resetPassword`, `signInWithGoogle` (navigateur du système, PKCE, retour
  `com.corabeille.app://login-callback` — Android, iPhone, Mac ; à déclarer dans Supabase ›
  Auth › URL Configuration › Redirect URLs).
- `lib/screens/login_screen.dart` : « J'ai un compte » / « Nouveau compte », Google, téléphone
  (nom et prénoms à la création), e-mail (mot de passe visible à la demande, mot de passe
  oublié).

## Lot 6 — Urgence abeilles, bulle, guide animé, autorisations (session A, 08/12/2026) — version 0.8.0

- `lib/screens/bee_alert_screen.dart` (`/urgence`) : sécurité d'abord (consignes et 118/117,
  gardés dans l'application même hors ligne), appel de l'équipe et WhatsApp, signalement
  (type, danger, lieu public/privé, position, ville, quartier, adresse, téléphone), suivi toutes
  les 15 s, code de confirmation du numéro, conditions, paiement Mobile Money (lieu privé).
  Si le signalement en ligne est fermé (réglage du back-office), seuls secours et contacts.
- `lib/ui/bee.dart` : abeille dessinée, alvéoles, abeille vivante (danse en huit, ailes).
- `lib/ui/bee_bubble.dart` : bulle déplaçable rangée contre le bord ; accès rapide (Urgence,
  boutique, panier, directs, Moi, masquer).
- Guide : fond noir et alvéoles dorées qui dérivent, illustrations animées, page
  d'autorisations sur téléphone (notifications, position, micro, caméra, photos ; « Tout
  autoriser ») avec `permission_handler` (module ajouté). Pas d'animation sans fin pendant les
  tests ni si le système demande moins d'animations.
- Tests : `test/bee_test.dart`.

## Lot 7 — raccourcis, tuile, widget, barre des tâches, icône abeille (session A, 08/12/2026) — version 0.9.0

La 0.8.0 n'a pas été publiée : `permission_handler` exige `compileSdk = 37` (corrigé ici).

- `lib/core/shortcuts.dart` : liens internes `com.corabeille.app://open/<page>` (`app_links`),
  appui long sur l'icône (`quick_actions` : Urgence abeilles, Boutique, Panier, Mes commandes),
  icône près de l'horloge sur ordinateur (`tray_manager`, API native : Ouvrir, Urgence,
  Boutique, Panier, Mes commandes, Quitter ; `window_manager` pour ramener la fenêtre). Sous
  GNOME, l'icône exige l'extension AppIndicator (Ubuntu l'a).
- Android (`Raccourcis.kt`) : tuile « Urgence abeilles » du volet des réglages rapides et widget
  d'écran d'accueil (Urgence, Boutique, Panier, Moi).
- `res/drawable/ic_stat_bee.xml` : abeille en silhouette pour les notifications (position en
  arrière-plan du livreur) et la tuile ; à reprendre pour les notifications FCM.
- Compilation Linux : `libx11-dev libxi-dev` en plus.

## Lot 8 — Google natif et espace personnalisé (session A, 08/12/2026) — version 0.10.0

- Google sur Android : sélecteur de compte du téléphone (`google_sign_in` 7, module ajouté),
  jeton d'identité avec nonce, `signInWithIdToken` (Supabase n'exige pas de captcha pour ce
  geste). Plus d'adresse Supabase affichée ni de retour par le navigateur. Client Android créé
  par le propriétaire chez Google (paquet `com.corabeille.app`, SHA-1 de la clé officielle) ;
  client Web : `kGoogleWebClientId` (`lib/core/config.dart`, identifiant public). iPhone et Mac :
  encore par le navigateur (client iOS à créer avec le compte Apple).
- `lib/ui/my_space.dart` : en haut du Fil pour une personne connectée, « Bonjour <prénom> »,
  Mes commandes, Mon panier, Mon compte et ses espaces (livreur dans l'application ;
  producteur, terrain, équipe ouverts sur corabeille.com en attendant leurs écrans natifs). Un
  livreur qui se connecte depuis « Moi » arrive directement dans son espace.

## Lot 9 — affichage et accessibilité, photo de preuve du livreur (session B, 08/12/2026) — version 0.11.0

Demande du propriétaire : boutons d'accessibilité et réglages liés à l'appareil ; module photo
approuvé (`image_picker`). Le guide de démarrage et la page d'autorisations existaient déjà
(session A, lots 6 et 8) : rien n'est doublé.

- `lib/core/display.dart` : `DisplayPrefs`, avec les mêmes réglages que le site (thème, taille du
  texte, contraste renforcé, mouvement réduit, économie de données, liens soulignés, langue).
  Ils sont gardés comme le guide : coffre sur téléphone, fichier `display_v1.json` sur
  ordinateur. `DisplayScope` les rend disponibles partout.
- `lib/main.dart` : thème clair, sombre ou de l'appareil ; langue choisie ; taille du texte et
  mouvement réduit appliqués EN PLUS du réglage de l'appareil (on ne peut que renforcer) ;
  contraste renforcé dans `buildTheme(highContrast:, underline:)`.
- `lib/screens/display_screen.dart` (`/affichage`) : ouvert par l'icône accessibilité du Fil et
  depuis Moi. Il propose aussi « Autorisations de l'appareil » (ouvre les réglages du système) et
  « Revenir aux réglages par défaut ».
- Économie de données : `NetImage` ne télécharge l'image qu'au toucher.
- Livreur, « Échec de livraison » avec photo de preuve obligatoire, comme sur le site :
  1. `courierProofUpload` donne l'emplacement signé ;
  2. `Api.uploadSigned` envoie la photo directement au stockage ;
  3. `courierProofAdd` l'enregistre ;
  4. `courierAction` « fail » signale l'échec.
- `welcome.dart` : `appDataDir()` rendu public (même dossier pour les réglages).
- Tests : `test/display_test.dart` (21 tests verts en tout).
- Pour lancer les tests en local sous Linux : `libgtk-3-dev libx11-dev libxi-dev pkg-config`
  (modules de la barre des tâches).

## Lot 10 — accessibilité poussée (session A, 08/12/2026) — version 0.12.0

Demande du propriétaire : « pousser les limites de l'ergonomie, de l'affichage et de
l'accessibilité ; utiliser les réglages de base de l'appareil, police et tout le reste ».
S'ajoute au lot 9 de la session B (sans le doubler).

- `DisplayPrefs` : texte jusqu'à 200 % (en plus de l'appareil), police (charte, très lisible
  Atkinson Hyperlegible — OFL dans `assets/fonts` —, police de l'appareil), texte en gras, texte
  espacé, niveaux de gris, densité (serré, normal, aéré), grandes zones de toucher (56), contour
  de sélection très visible, vibration au toucher, bulle abeille affichée ou non.
- Tout suit l'appareil (taille, gras, contraste, animations, thème) ; l'application ne peut que
  renforcer. L'écran montre les réglages actuels de l'appareil et un aperçu en direct.
- Les réglages suivent le compte : `/api/app/v1/moi` rend `display_prefs` (mêmes clés que le
  site, migration 0054) ; le plus récent gagne ; chaque changement repart par le pont
  (`profileUpdate { display_prefs }`). Gras, densité, grandes zones, gris : propres à l'appareil.
- Tests : `test/display_test.dart` (fusion avec le compte ; téléphone étroit à 200 % avec police
  très lisible et texte espacé : aucun débordement sur les onglets ni l'écran Affichage).

## Lot 11 — notifications du téléphone (session A, 08/12/2026) — version 0.13.0

- Modules approuvés par le propriétaire : `firebase_core`, `firebase_messaging`,
  `flutter_local_notifications`. Projet Firebase « CORABEILLE » (forfait Spark, **sans Google
  Analytics** ; collecte désactivée dans le manifeste).
- `lib/core/push.dart` : `PushService` (Android seulement ; iPhone et Mac après le compte Apple
  Developer). À la connexion : autorisation, jeton envoyé par `pushNativeRegister` ; renouvelé :
  renvoyé ; à la déconnexion : jeton détruit chez Firebase (`unregister`). Alertes reçues
  application ouverte : affichées par `flutter_local_notifications` ; alerte touchée : page de
  l'application par `routeForServerUrl` (jamais une page web).
- Canaux : `corabeille`, `corabeille_urgent`, `corabeille_discret` (mêmes noms que le serveur) ;
  icône `ic_stat_bee`, or de la charte `#C49A4A`.
- `google-services.json` : jamais versionné ; écrit par la compilation à partir du secret GitHub
  `GOOGLE_SERVICES_JSON`, puis effacé. Sans lui, le module Gradle n'est pas appliqué et
  l'application marche sans notifications.
- Gradle : `isCoreLibraryDesugaringEnabled` + `desugar_jdk_libs` 2.1.5 ; module
  `com.google.gms.google-services` 4.4.4. Windows : le module Firebase télécharge son SDK C++ au
  premier passage (durée de la tâche portée à 60 min).
- Serveur : migration 0168 et `src/lib/fcm.server.ts` (dépôt du site) ; secret Cloudflare
  `FIREBASE_SERVICE_ACCOUNT` à poser par le propriétaire.
- Tests : `test/push_test.dart` (5 cas) ; APK construite localement avec une configuration
  factice (module Gradle appliqué).

## Lot 12 — accueil selon le profil (session A, 08/12/2026) — version 0.14.0

- Demande du propriétaire : « que le système reconnaisse le profil et ouvre directement son
  interface adaptée, comme sur le site et l'application web ».
- `lib/core/profile.dart` : `homeRouteFor` = même règle que `homeFor` du site
  (équipe → `/equipe`, livreur → `/livreur`, producteur → `/producteur`, terrain → `/terrain`,
  membre → Fil). À l'ouverture (déjà connecté) et à chaque connexion depuis le Fil ou « Moi »,
  la personne arrive dans son espace ; jamais au milieu d'un achat ni par-dessus une page ouverte
  par un raccourci ou une notification.
- `lib/screens/staff_space.dart` : accueil de l'équipe, rôle par rôle, avec les vraies données du
  serveur (pont) : « À faire » (`dashboardTodo`), « Mes tâches » (`myTasks`), chiffres des 7 jours
  (`dashboardPulse`) ; blocage de sécurité de l'équipe (423) expliqué, avec la vérification sur le
  site. Chaque ligne ouvre sa page du back-office sur corabeille.com en attendant les écrans natifs.
- `lib/screens/work_spaces.dart` : accueils producteur (`producerHome`) et terrain (`fieldHome`).
- Limite connue : les comptes d'administration « gestion » (clé d'accès + code à 6 chiffres, sans
  e-mail ni mot de passe) ne peuvent pas encore se connecter dans l'application native ; prochaine
  étape : connexion par la liaison de la gestion (`gestionLinkCreate` / `gestionLinkPoll`), validée
  dans le navigateur du même téléphone.
- Tests : `test/profile_test.dart` (6 cas) ; `courier_test` adapté (le livreur arrive directement
  dans son espace).

## Lot 13 — connexion de l'équipe dans l'application (session A, 08/12/2026) — version 0.15.0

- Bouton « Connexion équipe (gestion) » sous la connexion habituelle. Les comptes de gestion n'ont
  ni e-mail ni mot de passe : l'application demande une liaison d'appareil (`gestionLinkCreate`),
  ouvre `corabeille.com/gestion/lier?c=…&app=1` dans le navigateur du téléphone, la personne
  valide avec son empreinte (après s'être connectée si besoin : `/gestion?suite=…` la ramène à la
  liaison), puis l'application reçoit la session (`gestionLinkPoll` → `token_hash` →
  `verifyOTP(magiclink)`) et arrive dans l'espace de l'équipe. Demande valable 2 minutes, session
  remise une seule fois. L'empreinte et le code restent sur le site.
- Le bouton « Revenir dans l'application CORABEILLE » de la page de gestion ouvre
  `com.corabeille.app://open/retour` (aucune page : l'application revient seulement devant).
- L'application se présente au serveur (`CORABEILLE-App/<version> (<système>)`) : la gestion
  affiche « Téléphone Android · application CORABEILLE ».
- Tests : `test/team_login_test.dart` (3 cas).

## Lot 14 — publication, notifications, renvoi du code, mise à jour intégrée (08/12/2026) — 0.16.0

- **Publication bloquée depuis 0.13.0** : GitHub ne fournissait plus de machine Mac (« job not
  acquired ») et la publication attendait le Mac. La tâche Mac est désormais facultative
  (`continue-on-error`) ; Android, Windows et Linux sont publiés sans elle.
- **Aucun téléphone inscrit aux notifications** (0 jeton en base) : `register()` / `onRegistered`
  de firebase_messaging 17 rendent un identifiant d'installation (FID), pas le jeton d'envoi FCM.
  Retour à `getToken` / `onTokenRefresh` / `deleteToken` (marqués dépréciés, mais seuls valables
  pour l'API HTTP v1).
- **« Renvoyer le code »** (`lib/ui/resend_code.dart`) : 60 s d'attente puis renvoi, à la
  connexion par téléphone et à l'ajout du numéro (compte à compléter) ; rappel que le code
  arrive par WhatsApp.
- **Mise à jour dans l'application (Android)** : téléchargement dans l'application avec
  avancement, empreinte SHA-256 comparée à celle publiée (fichier refusé sinon), puis
  installateur d'Android (canal `corabeille/maj` dans `MainActivity.kt`, FileProvider
  `${applicationId}.maj` limité au dossier `cache/maj`, permission `REQUEST_INSTALL_PACKAGES`).
  Android demande toujours « Installer » : une installation silencieuse n'est possible que par le
  Play Store. Notification du téléphone à chaque nouvelle version (une fois par version).

## Lot 15 — retour, verrouillage, réglages des notifications (08/12/2026) — 0.17.0

- Retour dans l'application après la connexion de l'équipe : `launchMode="singleTask"` (le lien
  `com.corabeille.app://open/retour` ouvrait une deuxième application au lieu de revenir dans
  la première) ; la page de gestion renvoie aussi automatiquement dans l'application après l'accord.
- Verrouillage : proposé dès que le téléphone a une empreinte, un visage OU un code / schéma
  (`isDeviceSupported`) ; le code du téléphone est accepté ; plus de reverrouillage pendant la
  fenêtre du code (pause ignorée pendant la vérification) ; verrouillage au retour après 30 s
  d'absence ; échec expliqué, « Me déconnecter à la place ».
- Écran « Notifications » (Moi → Notifications) : autorisation du téléphone (ou réglages
  Android), inscription de ce téléphone, son, familles reçues (mêmes réglages que le site),
  notification d'essai réelle (`pushNativeTest`).

## Lot 16 — back-office natif : commandes ; bulle sur tout le téléphone (08/12/2026) — 0.18.0

- Priorité du propriétaire : back-office natif de l'administrateur, en commençant par les
  commandes. `lib/screens/staff_orders.dart` : liste (filtres du site, recherche, pages de 25,
  « À rembourser (n) »), fiche (client, articles, montants, livraison, note, historique
  `orderEvents`) et étapes permises par le serveur (`next_states` → `changeOrderStatus`, avec
  confirmation ; le client est prévenu par le serveur). Entrée « Espaces de travail →
  Commandes » de l'espace de l'équipe (administration, boutique) ; « Commandes à préparer » y mène.
- Module approuvé : `flutter_overlay_window` (accord du propriétaire, 08/12/2026). Bulle abeille
  par-dessus les autres applications (`lib/core/phone_bubble.dart`, `lib/ui/phone_bubble_overlay.dart`,
  point d'entrée `overlayMain`) : visible quand CORABEILLE est en arrière-plan, menu « Ouvrir
  CORABEILLE », « Urgence abeilles », « Masquer » ; canal `corabeille/bulle` (MainActivity.kt) qui
  relance l'application sur la page. Réglage : Affichage → « Bulle abeille sur tout le
  téléphone » (autorisation Android « Afficher par-dessus d'autres applis »), ce téléphone seulement.

## Lot 17 — commandes vocales, partage vers CORABEILLE (08/12/2026) — 0.19.0

- `lib/core/voice.dart` : commandes vocales, même règle que le site (liste fermée de pages et
  recherches, jamais de paiement, d'envoi ni de réglage), pages de travail selon le profil
  (« commandes » = commandes des clients pour l'administration et la boutique, « mon espace » =
  espace du livreur, du producteur, du terrain ou de l'équipe). Écoute par la reconnaissance
  vocale d'Android (canal `corabeille/voix`, aucune autorisation micro demandée par CORABEILLE) ;
  sinon champ de texte. Entrées : micro de l'espace de l'équipe, bulle de l'application, bulle
  sur tout le téléphone, appui long sur l'icône (« Commande vocale », lien `open/voix`).
- « Partager vers CORABEILLE » (`intent-filter` SEND text/plain, canal `corabeille/partage`,
  `lib/core/share_in.dart`, `lib/ui/share_sheet.dart`) : chercher dans la boutique, chercher
  une commande (administration, boutique), signaler un essaim avec ce texte (description
  pré-remplie), ou ouvrir la page comprise. Rien n'est envoyé sans confirmation.
- Boutique et Commandes acceptent une recherche venue de l'extérieur (`?q=`).
- Non faisable hors Play Store : actions de l'Assistant Google (« Ok Google, … ») et mises à
  jour installées sans confirmation.

## Lot 18 — notifications visibles, sonores et vibrantes (08/12/2026) — 0.20.0

- Canaux v2 (`corabeille_alertes_v2` importance haute, `corabeille_urgent_v2` maximale,
  `corabeille_discret_v2` basse) ; les anciens canaux (importance normale : pas de bandeau) sont
  supprimés au démarrage — un canal Android garde à vie l'importance de sa création.
- Serveur : priorité FCM « HIGH » pour toutes les alertes (remise immédiate en veille),
  vibration, son et lumière par défaut, visibilité publique sur l'écran verrouillé.
- L'allumage de l'écran dépend aussi du réglage du téléphone (« Activer l'écran pour les
  notifications » / affichage permanent).

## Lot 19 — corrections signalées par le propriétaire (09/12/2026) — 0.21.0

- « Page Not Found / GoException … open/voix » : le routeur recevait lui-même les liens
  `com.corabeille.app://` en plus d'app_links. `flutter_deeplinking_enabled=false` (Android) et
  `FlutterDeepLinkingEnabled=false` (iPhone, Mac) ; filet `redirect` + `errorBuilder` (jamais de
  page d'erreur technique, retour au Fil).
- « Mes commandes » sur un compte de travail : le serveur réserve les achats aux membres. Les
  liens « Mes commandes » / « Mon panier » ne s'affichent plus que pour les membres ; sinon
  message clair et « Aller à mon espace ».
- Ordinateur : « Autorisations de l'appareil » ouvre les paramètres de confidentialité du système
  (Windows `ms-settings:privacy`, Mac Confidentialité, Linux centre de contrôle).

## Lot 20 — veille du téléphone (09/12/2026) — 0.22.0

- Notifications → « Ne pas endormir CORABEILLE » (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`) : Tecno, Infinix, Itel, Xiaomi retardent ou bloquent les notifications et la position en veille.
- Diagnostic serveur (0169) : dernier résultat d'envoi par téléphone dans `native_push_tokens.last_result`.

## Lot 21 — notification « Mettre à jour » (09/12/2026) — 0.23.0

- Serveur (`src/lib/native-release-announce.server.ts`, tâche planifiée toutes les 5 min) : à chaque version publiée, une notification par téléphone plus ancien (verrou `native_release_announced:<version>`). Depuis 0.23.0 : message « données seules », affiché par l'application avec le bouton « Mettre à jour », même application fermée (`pushBackgroundHandler`).
- Bouton ou notification touchés : `/maj` → vérification puis téléchargement et installateur Android aussitôt.

## 0.24.0 (09/12/2026)

- Version d'essai de la notification « Mettre à jour » sur un téléphone en 0.23.0 (demande du propriétaire : vérifier sur tous les appareils que la notification arrive avec son bouton).

## Lot 22 — appels qui sonnent, appels vidéo dans l'application (09/12/2026) — 0.25.0

- Modules approuvés (09/12/2026) : `flutter_callkit_incoming`, `daily_flutter` ;
  `permission_handler` ramené à ^12 (exigé par daily_flutter).
- Serveur : `kind: video_call` → message « données seules » `incoming_call` pour les applications
  ≥ 0.25.0 (`CALL_SINCE`), notification ordinaire avant.
- `lib/core/calls.dart` : écran d'appel plein écran (sonnerie, vibration, écran verrouillé),
  Répondre → `/appel/<id>`, Refuser → `videoCallClose(declined)`, appel accepté application
  fermée repris au démarrage. `lib/screens/call_screen.dart` : appel Daily (videoCallJoin,
  vidéo de l'autre en grand, la sienne en petit, micro, caméra, changer de caméra, raccrocher →
  videoCallClose(ended)). Ordinateur : l'appel s'ouvre sur le site.
- Livreur et technicien terrain : bouton « Appel vidéo avec l'équipe » (videoCallStart).

## Lot 23 — 0.26.0 (09/12/2026)
- Arrêt de la sonnerie à distance (`cancelIncomingCall`, message `call_cancel`) : répondu sur un
  autre téléphone, appelant qui raccroche (« Appel manqué »), sans réponse après 2 minutes.
- CI : Windows et Linux seulement pour une nouvelle version, Mac à la demande (« Run workflow »,
  case Mac ; le .dmg s'ajoute à la version déjà publiée) ; après publication, l'étape « Prévenir
  le site » appelle le webhook `/api/webhooks/application-native` (notification immédiate).
- Dépôt rendu public le 09/12 pour débloquer GitHub Actions (facturation) ; à remettre en privé
  à la demande du propriétaire (le site lit les versions avec son jeton : rien ne casse).

## Lot 24 — 0.27.0 (09/12/2026) : directs, rediffusions et image flottante
- Onglet « Directs » : nouvel onglet « Vidéos » (directsProgram) ; `/direct/:id` (LiveWatchScreen) :
  lecture HLS (video_player, module approuvé) du flux remis par directWatch (`player.hls`, même
  jeton signé et mêmes droits ls_can_watch que le site), commentaires (liveFeed toutes les 6 s,
  liveCommentPost pour un membre connecté), accès réservé expliqué (connexion / inscription).
- Image flottante Android 8+ : canal `corabeille/pip` (MainActivity.kt, `lib/core/pip.dart`) ;
  bouton dans le lecteur, et entrée automatique en quittant l'application pendant la lecture.

## Lot 25 — 0.28.0 (09/12/2026) : position en ligne et hors ligne
- `lib/core/tracking.dart` : `TrailQueue` (points sans réseau gardés dans un fichier, 500 au
  plus, 24 h, espacés de 8 s / 20 s) envoyés par `trackTrail` (serveur, migration 0170) dès que
  le réseau revient ; un refus du serveur les efface. Livreur : en course seulement.
- `FieldTracker` + `FieldTrackingCard` (espace terrain) : partage de position seulement avec le
  cadre accepté, pendant une mission ou les heures de travail (fieldPing, le serveur vérifie),
  application fermée comprise (notification permanente) ; s'arrête si le serveur répond « hors
  cadre ».

## Lot 26 — 0.29.0 (09/12/2026) : scanner partout
- `/scanner` (mobile_scanner, déjà approuvé) : QR, DataMatrix, Code 128, lampe, saisie à la main ;
  `lib/core/scan_target.dart` comprend le code (rien n'est autorisé ici, le serveur décide) :
  article CB-… ou lien /v/… → `/verifier/:code` (verifyUnit, même contrôle que /v du site) ;
  étiquette de colis (/admin/commandes?q=) → commande de l'espace équipe (admin, shop_manager) ;
  lien d'un direct → lecteur ; autre lien CORABEILLE → page de l'application ou le site ; autre
  site → demandé avant d'ouvrir ; texte → affiché, copiable.
- Ouvert depuis : widget (bouton « Scanner »), appui long sur l'icône, bulle, commande vocale
  (« scanner », « vérifier un produit »).
- Appareil photo du téléphone : liens d'application Android vérifiés (https://corabeille.com/v/…
  et /directs/…, `autoVerify`, `public/.well-known/assetlinks.json` du site avec l'empreinte
  publique du certificat de signature). Si la clé de signature change, mettre à jour ce fichier.

## Lot 27 — 0.30.0 (09/12/2026) : Mon compte
- `/compte` (`lib/screens/account_screen.dart`), depuis Moi → Sécurité : mêmes fonctions et règles
  que le centre de compte du site (accountGet, accountSendCode/VerifyCode, accountName, accountPhoneConfirm
  — code sur l'ancien puis le nouveau numéro —, accountEmailConfirm, accountPlace, accountPassword
  — mot de passe actuel ou code —, accountPrivate, accountHistory), plus « Télécharger mes
  données » (memberDataExport, fichier partagé) et « Supprimer mon compte » (memberDeletionState /
  memberDeletionRequest, si l'administration l'a ouvert). La pièce d'identité se dépose sur le site.

## Lot 28 — 0.31.0 (09/12/2026) : notifications dans l'application
- `/notifications` (`lib/screens/notifications_screen.dart`) : même historique que la page du site
  (notificationsPage, filtre « non lues », « Tout marquer comme lu », plus anciennes) ; toucher une
  notification l'ouvre toujours (titre, texte complet, date), la marque lue, boutons « Voir »
  (page de l'application, `appRouteForNotification`) ou « Ouvrir sur le site ».
- Nombre de non lues : `NotificationCount` (myNotifications à l'ouverture, au retour, toutes les
  minutes, à chaque notification reçue) ; cloche avec pastille dans le Fil, l'espace équipe, livreur,
  producteur, terrain ; pastille sur l'onglet Moi.
- `routeForServerUrl` : /notifications, profils (/membre/profil, /admin/mon-profil → /compte),
  /admin/commandes?q= → commandes de l'équipe, /admin → espace équipe, /terrain, /producteur.
- Site (même jour) : la page Notifications déplie chaque notification ; « Voir » et les alertes
  poussées mènent à la page du profil de la personne (`notificationUrl(n, user)`, `urlForPerson`).

## Lot 29 — 0.32.0 (09/12/2026) : icônes des raccourcis
- Appui long sur l'icône : chaque raccourci a son icône (pastille Or Miel, glyphe noir ; urgence
  rouge avec l'abeille blanche). Avant : robot Android par défaut, abeille blanche sur fond blanc.
- Source unique `tool/icones_raccourcis.py` → `res/drawable/ic_sc_*.xml` (Android, vectoriel),
  `ios/Runner/Assets.xcassets/ic_sc_*.imageset` (iPhone, PNG 1x/2x/3x), aperçu
  `tool/apercu_raccourcis.png`. `res/raw/keep.xml` empêche la réduction des ressources de les
  retirer (appelées par leur nom). Vérifié dans l'APK publié (aapt2).

## Lot 30 — 0.33.0 (09/12/2026) : préparation des commandes
- `/equipe/preparation` et `/equipe/preparation/:id` (`lib/screens/staff_preparation.dart`), rôles
  admin, shop_manager, operations_manager : listPreparableOrders, orderAllocation (lot conseillé,
  pots déjà rattachés), allocateUnit par la caméra (en continu) ou à la main (code ou lien /v/…),
  refus expliqué par le serveur, unallocateUnit, preparationShip (« Marquer expédiée » /
  « Prête au retrait ») ; livraison par livreur : état affiché. Accès depuis l'espace équipe
  (« Espaces de travail », et « Commandes à préparer »).

## Lot 31 — 0.34.0 (09/12/2026) : produits et stock
- `/equipe/stock`, `/equipe/stock/:id`, `/equipe/lot/:id` (`lib/screens/staff_stock.dart`), boutique et
  administration : staffStockOverview (nouvelle fonction serveur), filtre « stock bas », recherche ;
  fiche produit : stock, seuil, ajustement (produit sans code : quantité + motif, adjustStock),
  lots (listLots), mouvements et ventes (productStockHistory) ; lot : état des pots codés (getLot),
  rappel avec raison (recallLot). Nouveau lot : sur le site (formulaire long, à venir).

## Lot 32 — 0.35.0 (09/12/2026) : finances
- `/equipe/finances` (`lib/screens/staff_finance.dart`), administration et comptable : financeBoard
  (mode du moteur, arrêt d'urgence, soldes par journal), financeJournal (écritures, lignes débit /
  crédit, recherche), propositions : financeDecide (jamais sa propre proposition ; refus avec
  motif), financeCancel (retirer la sienne). Réglages, contre-passations, export : sur le site.

## Lot 33 — 0.36.0 (09/12/2026) : formations côté équipe
- `/equipe/formations`, `/equipe/formations/:id` (`lib/screens/staff_formations.dart`), administration
  et responsable académique : formationStaffList (nouvelle fonction serveur : publiées ou non,
  inscriptions par état), formationStaffBoard (encaissé, sessions et places, inscriptions filtrées :
  toutes / reste à payer / réglées ; appel du participant), formationRecordPayment (sur place ou
  virement, au plus le reste à payer). Fiche et sessions : sur le site.

## Lot 34 — 0.37.0 (09/12/2026) : contrôle des entrées
- `/equipe/entrees`, `/equipe/entrees/:id` (`lib/screens/staff_entry.dart`), équipe des événements
  (admin, academic_manager, commercial_manager, marketing_manager) : entryEvents (nouvelle fonction
  serveur), entryBoard (valides, entrés, à l'intérieur), entryScan en continu (entrée / sortie,
  badge), résultat vert ou rouge avec la raison du serveur, saisie à la main. Le scanner général
  envoie un billet CB-TK-… vers le contrôle des entrées (équipe) ou l'explique (autres).

## Lot 35 — 0.38.0 (09/12/2026) : studio des directs
- `/equipe/studio`, `/equipe/studio/:id` (`lib/screens/staff_studio.dart`), équipe des directs
  (ls_can_manage) : studioBoard (en direct, à venir, terminés), studioSave (nouveau direct en
  brouillon ou programmé), studioSync toutes les 10 s, studioCameraLink (page caméra du site dans
  le navigateur, lien signé court), regarder dans l'application, partager, studioEnd (confirmé),
  studioComments + studioCommentModerate (masquer, épingler). Clés OBS / Larix : sur le site.

## Lot 36 — 0.39.0 (09/12/2026) : terrain côté responsable
- `/equipe/terrain` (`lib/screens/staff_field.dart`), tuile pour admin et operations_manager ;
  l'accès réel est field_is_staff (admin ou rôles de field_settings.alert_roles), contrôlé par
  le serveur. fieldBoard toutes les 30 s ; onglets Alertes (vu : l'agent est prévenu ; résolue
  avec note ; carte), Équipe (position fraîche ou ancienne, appel, carte, messages
  fieldThread / fieldSendMessage), Missions (fieldSaveMission : nouvelle, annulation).
- Test : `test/field_staff_test.dart`.

## Lot 37 — 0.40.0 (09/12/2026) : notifications qui s'ouvrent, « Lu », suppression
- Liste (`notifications_screen.dart`) : toucher marque lue et ouvre directement la page
  (application, sinon site ; sans lien : texte complet) ; bouton (i) ou appui long = détails ;
  lue = « Lu » et reste dans l'historique ; passagères (`app_update`, `app`, `push_test`)
  retirées une fois lues ; glisser une lue ou « Supprimer les lues » (confirmé) →
  deleteNotifications (serveur : seulement les siennes, seulement lues).
- Barre du téléphone (`push.dart`) : `data.nid` du serveur ; la notification touchée est marquée
  lue (markNotificationsRead) puis sa page s'ouvre ; contenu caché JSON {url, nid}
  (`notificationPayload` / `readNotificationPayload`, anciens liens seuls compris).

## Lot 38 — 0.41.0 (09/12/2026) : relation client
- `/equipe/clients`, `/equipe/clients/:id` (`lib/screens/staff_crm.dart`), tuile pour admin,
  commercial_manager, marketing_manager (CONTACT_READERS du site). contactsSearch (recherche,
  vues Tous / Prospects / À relancer, étapes avec nombres, pages de 25), contactSave (nouvelle
  fiche ; doublon d'e-mail → ouvrir la fiche existante ; étape, statut prospect, prochaine
  action, accord de relance APDP daté par le serveur), contactGet, contactHistory (commandes →
  /equipe/commandes?q, formations, messages, journal), contactLogContact (WhatsApp / e-mail
  seulement avec l'accord pour ce canal, puis ouverture de l'application). Marketing : lecture
  seule, sans téléphone ni notes (le serveur ne les envoie pas). Effacement APDP : sur le site.
- Test : `test/crm_test.dart`.

## Lot 39 — 0.42.0 (09/12/2026) : réglages de l'équipe (première vague)
- `/equipe/reglages`, `/equipe/reglages/:key` (`lib/screens/staff_settings.dart`) : mêmes 15
  catégories et mêmes rôles que settingsCatalog.js du site (Activité / Plateforme, recherche).
- Natives : terrain (fieldBoard / fieldSaveSettings), commandes (orderDelaysGet / Save,
  orderChatSettings, deliveryProofSettings), finances (→ /equipe/finances), modules
  (moduleStates, moduleSetEnabled, moduleSwitchBoard), ia (aiSettingsGet / Save), services
  (platformHealth), historique (settingsHistory).
- Identité (`lib/core/identity.dart`, confirmIdentity) : empreinte, visage ou code du téléphone
  avant chaque enregistrement (sinon confirmation explicite) ; refus = rien n'est envoyé. Le
  serveur vérifie session, sécurité de l'équipe et rôle, et inscrit l'auteur.
- Temps réel : relecture toutes les 20 s et au retour dans l'application, sauf pendant une saisie.
- Sensibles (comptes, sécurité) : site, administration seule, après confirmation d'identité.
  Pas encore natives (entreprise, ventes, livraison, producteurs, directs, communication) :
  administration → site ; autres rôles → « prochaine version », aucun lien.
- Test : `test/settings_test.dart` (FakeAuth.bioAvailable ajouté).

## Lot 40 — 0.43.0 (09/12/2026) : réglages, deuxième vague (livraison, ventes, entreprise)
- Livraison (`settings_delivery.dart`) : fleetBoard (répartition, tarifs par engin, point de
  départ avec « ma position », règles), fleetSaveSettings, fleetSaveRate, courierPolicyGet /
  courierPolicySave, courierRhythmPolicySave. Bornes du serveur vérifiées avant l'envoi.
- Ventes et Entreprise (`settings_management.dart`) : getManagementSettings /
  saveManagementSettings (seules les clés de la rubrique), saveDeliveryZone. Boutique : lecture.
  Sous-rubriques encore sur le site (administration) : acomptes par produit, annulation, alertes
  favoris, abonnements, fidélité, suppression de compte, photos de profil, étiquetage, taux de
  taxe, AIB détaillé, groupes de taxe des formulaires payants.
- Helpers publics dans `staff_settings.dart` : LiveReload, saveWithIdentity, readOnlyNote,
  jsonMap, jsonList. Restent « prochaine version » : producteurs, directs, communication.
- Outil : ne formater que les fichiers touchés (`dart format <fichiers>`), jamais tout `lib`.

## Lot 41 — 0.44.0 (09/12/2026) : réglages, troisième vague (producteurs, communication, directs)
- `settings_more.dart` (base `_SettingsState` : relecture en direct, `commit` = identité puis
  appels dans l'ordre, arrêt au premier refus) :
  - Producteurs : producersBoard / producersSaveSettings (module, commission 0–60 % par
    catégorie, relevés, invendus, contrat), directBoard / directSettingsSave (vente directe).
  - Communication : contactsAutoFeed(Save), payMessagesRead / payMessageSave (6 messages),
    referralSettings(Save) (événements, type de récompense par profil), translationSettings /
    translationSave.
  - Directs : liveSettingsGet / liveSettingsSave ; relais et clés de diffusion (secrets) en
    lecture, gestion sur le site pour l'administration seule.
- Les 15 catégories du site sont natives ; seules Comptes et Sécurité (sensibles) ouvrent le
  site, administration seule, après confirmation d'identité.

## Lot 42 — 0.45.0 (09/12/2026) : sous-rubriques de Ventes et d'Entreprise
- `settings_extras.dart` (liens sous Ventes / Entreprise, base `_Base`) : acomptes
  (depositSettings / Save), annulation par le client (memberCancelSettings / Save), alertes
  favoris (favoriteAlertsSettings / Save), abonnements (subscriptionSettingsGet / Save : rythmes,
  remise, rappel, délai, produits), fidélité (loyaltySettingsGet / Save : niveaux vérifiés,
  échange), suppression de compte (accountDeletionAdmin, Save, Cancel ; administration), taux de
  TVA (taxSettings / Save) et AIB (aibSettings / Save) pour l'administration.
- Restent sur le site (administration) : copie des photos de profil (opération technique),
  clients d'étiquetage (clés secrètes), groupe de taxe des formulaires payants (lecture directe
  de la base côté site).

## Lot 43 — 0.46.0 (09/12/2026) : espace producteur natif, « Mes tâches »
- `producer_space.dart` (`/producteur`, remplace l'accueil de work_spaces.dart, plus de bouton
  vers le site) : onglets Accueil, Produits (producerSetAvailable, producerWithdrawProduct
  confirmé, part du producteur = prix − commission), Retraits (producerMarkReady,
  producerConfirmCollection avec le code à 6 chiffres du livreur, puis producerPickupHandover :
  code à donner), Argent (relevés, ventes), Messages (producerThread / producerMessagePost,
  annonces). Relecture toutes les 30 s et au retour.
- `my_tasks.dart` (`/equipe/taches`) : myTasks (serveur : + description, notes),
  updateAssignedTask ; commande confiée → commandes de l'application. La tuile de l'espace
  équipe n'ouvre plus le site.
- Comptable : Finances (déjà natif) + Mes tâches → plus aucun renvoi vers le site.
- Reste pour le producteur : dossier d'inscription, zone, proposition et modification de
  produit (envois de fichiers), réglages du gestionnaire. Technicien terrain : missions natives.

## Lot 44 — 0.47.0 (09/12/2026) : espace technicien terrain natif ; liens du site pour l'administration seule
- `field_space.dart` (`/terrain`) : bouton URGENCE (fieldRaiseAlert : type, précisions, position
  si disponible), appel de l'équipe, appel vidéo, note d'information et accord (fieldConsent,
  version 2026-11-08, mêmes six paragraphes que le site), partage de position
  (FieldTrackingCard), missions (fieldMissionAct start / end avec compte rendu, itinéraire),
  alertes récentes, messages (fieldSendMessage). Chaque action porte un client_id (UUID v4).
  Photos de mission : prochaine version.
- `work_spaces.dart` ne garde que FieldTrackingCard (plus d'accueil générique ni de bouton
  « espace complet »).
- `AdminOnly` (staff_space.dart) : les liens restants vers le site (back-office, formations,
  finances, studio OBS, nouveau lot, préparation hors cas prévus, « À faire » sans écran natif)
  ne s'affichent qu'à l'administration (rôle lu sur le serveur).
- Liens laissés à tous, volontairement : vérification de sécurité de l'équipe (première
  connexion, obligatoire), inscription à un direct réservé aux inscrits (membre), QR code d'une
  page publique du site, appel vidéo sur ordinateur.
- Règle de formatage : ne jamais lancer `dart format` sur un fichier existant (style du dépôt
  différent) ; seulement sur les fichiers créés dans le lot.

## Lot 45 — 0.48.0 (10/12/2026) : socle du design (charte officielle stricte), appareils, retours tactiles
- Décision du propriétaire (10/12/2026) : charte officielle v1.0 stricte ; fonctions du téléphone
  prioritaires : appareil photo, biométrie et sécurité, hors ligne, vibrations / sons / widgets ;
  mise à jour instantanée ; plus aucun écran vers le site, même pour l'administration.
- `theme.dart` : Or Miel #D4AF37, Noir #000000, Crème #F8F8F8, Sauge #A0B099, Grège #B5A595 ;
  Playfair Display (titres, titleMedium compris), Open Sans (texte ; police ajoutée, OFL ;
  Inter retirée). Texte doré sur fond clair : #7A5C0B (5,88:1) ; or pur jamais en texte sur
  crème (1,98:1). Séparateurs dorés fins, champs, puces, onglets, dialogues, feuilles,
  messages flottants, barre latérale.
- `ui/honeycomb.dart` (motif d'alvéoles 10–20 %), `ui/frame.dart` (WideFrame : pages
  centrées et encadrées sur tablette / ordinateur, appliqué à toutes les pages hors onglets par
  `_framed` dans main.dart), `core/haptics.dart` (tap, succès, erreur, alerte SOS toujours).
- `test_apercu/` : aperçus réels (polices chargées) — `flutter test test_apercu --update-goldens`,
  images dans test_apercu/png (hors suite habituelle).
- Note : l'or du site (#C49A4A) diffère de la charte stricte de l'application (#D4AF37).

## Lot 46 — 0.49.0 (10/12/2026) : ouverture animée, guide du profil, assistante l'Abeille
- Références du propriétaire : vidéos d'ouverture (Supabase, Firebase, Slack) et dessins
  d'abeilles et d'alvéoles (inspiration seulement : images signées, aucune copiée).
- `ui/hive_art.dart` : dessins originaux animés — HoneyCell (alvéole qui se remplit de miel,
  vague, coulure et goutte, abeille en orbite), IntroAnimation (grappe d'alvéoles, miel, logo,
  abeille en vol courbe, nom lettre par lettre, ~2,8 s, un toucher la passe). Mouvement réduit
  et essais : image finale.
- Bienvenue (`welcome_screen.dart`, première ouverture, une fois) : ouverture animée, alvéoles de
  miel, choix FR / EN, bouton Retour, deux colonnes sur tablette et ordinateur.
- Guide du profil (`guide_screen.dart`, `/guide`) : une fois par compte et par profil après
  connexion ou inscription (`core/guide_store.dart`, `guideStore` dans main.dart), étapes selon
  le rôle (mêmes rôles que les tuiles), « Essayer maintenant » ouvre le vrai écran ; toujours
  accessible : Moi › Guide et assistante, bouton (?) des espaces (HelpButton).
- Assistante (`assistant_screen.dart`, `/assistant`) : appGuideStatus / appGuideAsk (serveur :
  src/lib/app-guide.server.ts ; écrans du profil, route validée, quota, passage de main),
  questions suggérées par profil, « Ouvrir » l'écran proposé.
- Essais : `test/flutter_test_config.dart` (guide déjà vu partout), `test/guide_test.dart`,
  profile_test (guide après connexion). Aperçus : test_apercu (ouverture, bienvenue, guide,
  assistante).

## Lot 47 — 0.50.0 (10/12/2026) : ouverture une seule fois, films réalistes, finitions douces
- Ouverture (propriétaire, 10/12/2026) : première installation → animation puis bienvenue ;
  mise à jour → animation seule, une fois ; ensuite jamais (sauf données effacées ou
  réinstallation). `core/welcome.dart` garde la VERSION vue (`welcome_seen_version` ;
  l'ancien `welcome_seen_v1` = vue sur une ancienne version). « Revoir le guide de bienvenue »
  retiré d'À propos (remplacé par le guide du profil) ; seuls les guides de profil se revoient.
- `ui/brand_video.dart` : films réalistes du site (public/media/fonds, ~2,5 Mo dans
  assets/media) en fond, muets, en boucle, voile sombre ; image fixe pendant le chargement, en
  mouvement réduit, dans les essais et sous Windows / Linux. Ouverture : pollen doré ;
  bienvenue : coulée de miel ; guides : savane du matin.
- Thème : échelle 32 / 24 / 20 / 16 / 14 / 12, interlignes aérés, boutons plus généreux
  (rayon 16, marges 24×14), cartes rayon 20, champs 14, toucher InkSparkle, transitions
  FadeForwards (Android, Windows, Linux) et Cupertino (iPhone, Mac) — dépendance cupertino_ui.
- Abeilles photoréalistes : aucun film ni photo d'abeille réelle dans le projet ; à fournir par
  le propriétaire (son rucher) ou sous licence, puis à intégrer comme les films.

## Lot 48 — 0.51.0 (10/12/2026) : abeille 3D photoréaliste (vraies ombres, vraies ailes)

- Demande : « une abeille totalement en 3D photoréaliste avec de vraies ombres et de vraies ailes ».
- Modèle original construit dans Blender (Cycles), script reproductible `tool/abeille3d/bee.py` : poils (particules), bandes de l'abdomen, yeux brillants, antennes, pattes articulées avec pelote de pollen, ailes translucides irisées à nervures qui battent, ombre portée réelle (sol « attrape-ombre »), fond transparent.
- Rendus : `assets/bee/abeille_vol.webp` (boucle animée 12 images, battement d'ailes avec flou de mouvement) et `assets/bee/abeille.png` (au repos, 512 px).
- `lib/ui/real_bee.dart` (`RealBee`) : vol avec léger flottement ; image fixe si mouvement réduit ou en test.
- Remplace l'abeille dessinée partout : `LiveBee` (bienvenue, assistante, bulle), `BeeMark` (bulles, alertes, affichage), orbite de `HoneyCell` et abeille de l'animation d'ouverture. Le logo n'est pas touché.
- Pour refaire le rendu : `python bee.py <sortie> <largeur> <échantillons> <images> fly|still` avec bpy 5.x, puis ffmpeg `libwebp_anim` (voir l'en-tête du script).

## Lot 49 — 0.52.0 (10/12/2026) : organisation « cartes pour les chiffres, grilles pour les modules, listes compactes pour les réglages »

- Briques communes `lib/ui/dashboard.dart` : `KpiGrid`/`KpiCard` (chiffres, bord doré quand une action est attendue), `ModuleTile` (icône, nom, état, pastille), `ActionGrid` (actions rapides), `ListGroup`/`CompactTile` (listes groupées serrées), `SimpleGrid`, `columnsFor` (téléphone < 600, tablette 600–1000, ordinateur ≥ 1000).
- Accueil de l'équipe (`staff_space.dart`) : chiffres des 7 jours en petites cartes, « À traiter aujourd'hui » sans les rubriques à zéro (chaque rubrique ouvre l'écran natif qui la traite : `todoRoute`), actions rapides réelles selon le rôle (Préparer, Entrées, Scanner, Nouveau contact, Nouvelle mission, Mes tâches ; 4 au plus), espaces de travail en tuiles regroupées Commerce / Opérations / Administration avec pastilles. Ordinateur : panneau « À traiter » et « Mes tâches » à droite.
- `/equipe/clients?nouveau=1` et `/equipe/terrain?nouveau=1` ouvrent directement la création (contact, mission) ; le serveur contrôle toujours le droit.
- « Moi » : carte profil (initiales, nom, rôle, numéro), puis Compte (Mon compte, commandes du membre, espaces de travail — tous ouvrent maintenant leur espace natif —, empreinte/visage), Préférences (Notifications, Accessibilité, Apparence, Langue), Assistance (Guide, Demander à l'Abeille, À propos), puis Se déconnecter. Deux colonnes sur grand écran.
- Réglages des notifications : carte « Ce téléphone » (autorisation, batterie, son, essai), puis « Quoi recevoir ? » en 5 petites cartes de familles avec cases à cocher (Commerce, Terrain et matériel, Formations et diffusion, Communication, Compte et application). Mêmes familles et mêmes fonctions du serveur.
- Affichage et accessibilité : 7 rubriques (Apparence, Texte, Couleurs et mouvement, Toucher et repères, Langue, Données mobiles, Appareil). Téléphone : barre de rubriques en haut et liste compacte ; tablette : cartes sur deux colonnes ; ordinateur : menu permanent à gauche et rubrique à droite. `/affichage?section=appearance|language…` ouvre directement une rubrique.
- Pages larges sur ordinateur (1280 au lieu de 920) : accueils d'espace, réglages, notifications, affichage (`_kWideRoutes` dans main.dart).

## Lot 50 — 0.53.0 (10/12/2026) : toutes les rubriques « À faire » natives

- Demande : « tout ses rubriques redirigent encore vers le site […] la règle est que tout doit être natif ».
- `todoRoute` couvre les 11 rubriques de `dashboardTodo` ; plus aucun renvoi vers le site depuis « À faire » (une rubrique sans écran reste simplement non cliquable). Bouton « Ouvrir le back-office complet sur le site » retiré.
- Nouveaux écrans : `staff_diagnostics.dart` (`/equipe/diagnostics`, portées, prendre/libérer ou confier, statut, rapport et recommandations, photos signées ; « Rapport envoyé » demande la confirmation d'identité), `staff_articles.dart` (`/equipe/articles`, brouillons/publiés, éditeur, publication, suppression confirmée ; fonction serveur ajoutée `blogPostsList`), `staff_accounts.dart` (`/equipe/comptes?onglet=invitations|mandats|taches|lieux` : inviter avec lien à copier/partager, annuler, prolonger un mandat, accepter/refuser une demande de tâche, accepter/refuser une demande de lieu ; chaque décision avec confirmation d'identité).
- Accueil : tuiles Articles (Commerce), Diagnostics (Opérations), Comptes de l'équipe (Administration). Espace technicien terrain : carte Diagnostics.
- Équipe bloquée par la sécurité : vérification du lieu dans l'application (position GPS → `staffPlaceCheck`, demande `staffPlaceRequest`, code de secours `staffPlaceRecovery`). Reste hors application : l'activation de la connexion sécurisée par clé d'accès (WebAuthn), à faire dans un prochain lot.
- Notifications : les liens `/admin/...` ouvrent l'écran natif correspondant (`routeForServerUrl`).
- Reste à rendre natif (liens administrateur) : traçabilité (stock), studio /admin/directs, formations, préparation, réglages sensibles, scanner (liens inconnus), directs publics, appel vidéo sur ordinateur.

## Lot 51 — 0.54.0 (10/12/2026) : nettoyage, doublons, sécurité

- Demande : « optimise, sécurise, arrange, nettoie et supprime les doublons et les pages vides ».
- Doublons : `lib/core/json.dart` (`jsonMap`, `jsonList`, `asInt`, `asIntOrNull`) remplace les petites fonctions `_map`/`_list`/`_int` recopiées dans 21 écrans (et `jsonMap`/`jsonList` qui vivaient dans staff_settings.dart). `models.dart` garde sa variante (elle ignore les éléments non objets).
- Supprimé car inutilisé : `BeePainter` (ancienne abeille dessinée, remplacée par l'abeille 3D), le film `FV-01_alveoles-lumiere` (1,6 Mo, jamais affiché), `screenClassOf`/`ScreenClass`, `kModuleKeys`, `kPayMessageKeys`, `kNotifFamilies`, 33 textes jamais affichés (dont l'ancien « Ouvrir le back-office », « Espace bientôt natif », « Faire la vérification sur le site »).
- `work_spaces.dart` renommé `field_tracking.dart` (il ne contient que la carte de partage de position du technicien).
- Sécurité Android : `allowBackup="false"` et `fullBackupContent="false"` (pas de sauvegarde des données de l'application : session et réglages chiffrés ; l'animation d'ouverture ne revient donc qu'après effacement des données ou réinstallation, comme demandé), `usesCleartextTraffic="false"` (aucune connexion http), permission FOREGROUND_SERVICE déclarée deux fois → une.
- Publication : APK et AAB compilés avec `--obfuscate --split-debug-info=build/symboles` (code Dart illisible une fois décompilé ; les symboles restent dans la construction, jamais publiés).

## Lot 52 — 0.55.0 (10/12/2026) : plus aucun renvoi vers le site depuis l'espace de l'équipe

- Demande : « tout l'intégrité de la plateforme totalement native ».
- Réglages › Comptes et Sécurité : `TeamAccountsScreen` avec deux onglets de plus — Membres (`adminUsers` : chiffres, recherche, équipe seulement ; suspendre/réactiver `adminSetUserStatus`, retirer le profil `adminRevokeRole`, fermer le compte `adminCloseAccount` avec e-mail à recopier) et Sécurité (`staffSecBoard` : demandes de lieu, lieux de travail ajoutés/modifiés avec la position du téléphone `staffPlaceSave`, exigences par rôle et délais `staffSecSaveRules`). `_OnSite` et le type « sensible » supprimés.
- Formations : fiche (`FormationEditor`, nouvelle fonction serveur `formationStaffGet` ; les champs non affichés sont renvoyés tels quels) et sessions (`SessionsEditor`, liste complète envoyée à `formationSaveSessions`) ; « Nouvelle formation » ; groupe de taxe DGI (`TaxGroupField`, administration).
- Finances : export du journal en CSV partagé (`financeExport`), contre-passation proposée (`financePropose` reverse), réglages du moteur proposés (`financePropose` settings, contre-signés), arrêt d'urgence (`financeQuick` kill).
- Stock : « Nouveau lot » natif (`registerLot`, rucher du carnet `apiariesForLots`).
- Préparation : l'état « none » affiche une explication (plus de bouton vers le site).
- Studio : section Diffusion (`BroadcastSection` : clés OBS/Larix `studioIngest` masquées par défaut et copiables ; relais `studioOutputAdd/Toggle/Remove`). Réglages › Directs : relais permanents (`destinationSave`, `destinationArchive`).
- Réglages › Ventes : carte Étiquetage (`labelingSettings/Save/ClientCreate/ClientRevoke`, clé montrée une seule fois) et copie des photos de profil (`profilePhotosState/Copy`).
- Notifications et scanner : une adresse du site ouvre toujours la page de l'application (sinon le texte complet), jamais le navigateur.
- Direct réservé aux inscrits : bouton vers la fiche de la formation ou de l'évènement dans l'application.
- Nettoyage : `AdminOnly` supprimé (plus utilisé), boîte de motif commune `lib/ui/reason_dialog.dart` (finances et comptes), contrôleurs de texte des boîtes gérés par leur widget (plus d'erreur « controller used after dispose »).
- Restent hors application : appel vidéo sur ordinateur (pas de SDK natif sur Windows/Linux, le navigateur s'ouvre), activation de la clé d'accès de l'équipe (WebAuthn), validation d'une connexion au site depuis le téléphone (`team_login`, voulue). Prochain lot : inscription native aux formations et évènements (paiement compris).

## Lot 53 — 0.56.0 (10/12/2026) : temps réel entre appareils, photos du profil, mise en page des espaces

- Demande : « la synchronisation entre appareils et les comptes sur site, application web, en temps réel ; ajouter sa photo de profil et sa photo de couverture ; appliquer les règles de design à chaque page selon l'interface ».
- Temps réel : `lib/core/live_sync.dart` (`LiveSync`, abonnement Supabase Realtime suivi par `SupabaseAuthService` : `account_sync` de 0172, `account_states`, `orders` ; mixin `SyncRefresh`). Branché sur `LiveReload` (tous les réglages), la cloche (`NotificationCount`), Notifications, accueil de l'équipe, Moi, Mes commandes, Mes tâches, commandes et préparation de l'équipe, affichage (profil) et changement de rôle. Une notification reçue application ouverte émet aussi le signal. Côté site : `src/lib/accountSync.js` dans `AuthContext`. **0172 non appliquée** : en attente de l'accord écrit ; sans elle, les écrans gardent leur relecture régulière (et `account_states`/`orders` sont déjà en temps réel).
- Photos : `lib/ui/profile_header.dart` (couverture 150 points, photo ronde, appareil photo ou galerie, retirer) ; `AuthService.uploadProfilePhoto` (dossier `media/<compte>/profile/`, comme le site) puis `profileUpdate` ; `Me.avatar`, `Me.cover` (`/moi` rend `cover`).
- Mise en page : accueil producteur (chiffres, actions rapides vers les onglets, « À traiter » ; deux colonnes sur grand écran), technicien terrain (chiffres ; missions à gauche, suivi, alertes et messages à droite sur grand écran), livreur (chiffres ; rail à gauche à partir de 840 points au lieu des onglets du bas), Réglages (lignes compactes ; sur ordinateur, menu à gauche et rubrique à droite, `SettingsSectionScreen(embedded: true)`), lignes de liste de toute l'application plus serrées (thème `ListTileThemeData`).
- Nettoyage : `lib/core/ids.dart` (`newUuid`) remplace deux copies.

## Lot 54 — 0.57.0 (10/12/2026) : réorganisation des pages et paramètres de l'administration

- Demande : « la réorganisation de toutes les pages et paramètres de l'administration ».
- `lib/ui/sectioned_list.dart` (`SectionedList`) : les enfants sont découpés en sections à chaque séparateur (et, avec `splitOnTitles`, à chaque titre) ; chaque section devient une carte ; une colonne sur téléphone, deux colonnes équilibrées à partir de 900 points ; petit espace entre les champs, un peu plus sous un titre. Appliqué aux 10 pages de réglages (terrain, commandes, modules, IA, livraison, producteurs, communication, directs, ventes/entreprise, réglages supplémentaires) et aux fiches de détail (commande, produit, lot, formation, contact, diagnostic).
- `AdaptiveListGroup` (dashboard.dart) : listes d'éléments en liste groupée compacte (une carte, lignes séparées d'un filet) ; deux colonnes à partir de 900 points. Appliqué aux listes Commandes, Stock, Préparation, Formations, Entrées, Relation client, Studio, Terrain (équipe et missions). `AdaptiveCards` pour les cartes riches (Mes tâches).
- Listes déroulantes : `isExpanded: true` partout (19), plus de débordement sur colonne étroite ou petit téléphone.
- Outils de transformation gardés hors du dépôt (/home/claude/tools) ; aucune logique métier changée : mêmes clés, mêmes fonctions du serveur, mêmes tests.

## Lot 55 — 0.58.0 (10/12/2026) : correctif — boucle de la page profil et arrêt de l'application

**Incident.** Avec 0.56.0 / 0.57.0, la page « Moi » se rechargeait en boucle, l'appareil photo et la galerie ne s'ouvraient plus, puis Android affichait « CORABEILLE s'arrête systématiquement » à chaque ouverture.

**Cause.** Au signal temps réel « profil », l'application relisait le compte puis renvoyait ses réglages d'affichage même identiques (`profileUpdate display_prefs`). Cette écriture déclenchait le déclencheur `profiles` (0172), qui renvoyait un signal « profil »… boucle sans fin, mémoire saturée, arrêt par Android.

**Correctifs.**
- Client : un signal ne provoque jamais d'écriture (`displayPushNeeded` : jamais depuis un signal, jamais après application du compte, seulement si l'appareil est strictement plus récent). Test de non-régression dans `live_sync_test`.
- Serveur : migration 0173 (`docs/lot-4/0173_synchro_profil_visible.sql`, hub) : le signal « profil » n'est émis que si un champ visible change (nom, photo, couverture, ville…), plus pour `display_prefs`, le thème ou la date de mise à jour. Débloque aussi les 0.56/0.57 déjà installées dès son application.

**Protections ajoutées (tous profils, toutes pages).**
- `LiveSync` : au plus un signal par sujet toutes les 1,5 s (les suivants sont regroupés en un seul) ; disjoncteur : plus de 15 signaux d'un sujet en 60 s → sujet coupé 2 min.
- Minuteries mises en pause quand l'application est en arrière-plan et ralenties quand le temps réel fonctionne : compteur de notifications, réglages en direct, espaces terrain/producteur/livreur/équipe terrain, alertes abeilles, studio, fil d'un direct.
- Page « Moi » : garde l'affichage pendant la relecture (plus de clignotement ni de reconstruction de la page pendant le choix d'une photo).
- Photo de profil/couverture : si Android ferme l'application pendant que l'appareil photo est ouvert, la photo prise est récupérée au retour (`retrieveLostData`) et envoyée.

**Pour les téléphones bloqués :** appliquer 0173 (immédiat) ou installer 0.58.0 depuis la page de téléchargement du site.

## Lot 56 — 0.59.0 (10/12/2026) : Studio natif complet, règles acceptées dans l'application

**Studio (`lib/screens/studio_more.dart`, branché dans `staff_studio.dart`)** — même contenu que /admin/studio du site, sans renvoi :
- Programmes de directs : liste en cartes, création/modification (période ≤ 3 mois vérifiée), publication (invitations + annonce), relance, annulation, ajout d'un direct au programme, filières (ajout, pause), ordre de passage glissable avec minutes, producteur « en cours » pendant le direct.
- Un direct : modification complète (titre, description, mots-clés, visibilité, commentaires, participation, date, rediffusion, et pour une formation : accès, durée de rediffusion, seuil de présence) en gardant formation, session, événement, image et programme ; publication d'un brouillon ; rediffusion après la fin ; boutons pour les spectateurs (produit, formation, événement, page, lien ; masqués tant qu'on ne les montre pas) ; participants (demandes acceptées/refusées, retrait, invitation par recherche de membre) ; présence (corrigée à la main avec motif). Deux colonnes sur grand écran.
- Reste sur le site : la diffusion avec la caméra du téléphone (page caméra WebRTC) — à rendre native avec un module WebRTC (WHIP) dans un lot suivant.

**Règles (`lib/ui/legal.dart`)** : case jamais cochée d'avance à la création de compte (e-mail et téléphone ; le serveur garde l'accord, support « native ») ; après chaque connexion ou changement de rôle, `legalStatus` dit ce qui reste à accepter et une page plein écran demande l'accord (`legalAccept`) ; textes lus dans l'application (`/api/documents-legaux`), « Nos règles » et « Notre histoire » dans À propos ; ancien texte « espaces à venir » retiré.

**Parité** : `docs/PARITE-NATIF.md` (relevé automatique, à relancer après chaque lot).

## Lot 57 — 0.60.0, session B (10/12/2026) : l'application s'adapte aux ressources de l'appareil

**Règle du propriétaire (10/12/2026).** L'application native s'adapte aux ressources de chaque
appareil, pour chaque profil : un écran ne montre jamais une action que l'appareil ne sait pas
faire, il propose le moyen prévu pour cet appareil. Exemples donnés : un ordinateur ou une
télévision ne scanne pas avec sa caméra ; un téléphone ne gère pas une diffusion venant de
plusieurs appareils.

**Source unique : `lib/core/capabilities.dart` (`DeviceCaps.of(context)`).** Aucun écran ne refait
sa propre détection.

| Appareil | Scan | Photo | Directs |
|---|---|---|---|
| Téléphone | caméra intégrée | oui | caméra et micro de l'appareil (avant/arrière), partage d'écran |
| Tablette | caméra intégrée, douchette | oui | comme le téléphone |
| Ordinateur | douchette USB/Bluetooth, téléphone jumelé, caméra branchée (Mac seulement : le module de scan ne gère pas Windows/Linux), saisie | fichier seulement | OBS ou autre logiciel/appareil externe : clés de diffusion, réglages OBS conseillés ; relais vers les réseaux |
| Télévision, montre | non | non | regarder seulement (pas de studio) |

**Ce qui change.**
- Scanner (`scanner_screen.dart`), préparation (`staff_preparation.dart`), contrôle des entrées
  (`staff_entry.dart`) : sur ordinateur, plus de zone caméra noire ; panneau `lib/ui/scan_panel.dart`
  (douchette, téléphone, saisie, caméra branchée sur Mac). Le champ de saisie prend la main, se
  vide et la garde après chaque code (une douchette tape le code puis « Entrée »).
- Espace équipe (`staff_space.dart`) : préparation, entrées et scanner absents d'un appareil sans
  moyen de scan ; studio absent d'une télévision ou d'une montre.
- Studio (`staff_studio.dart`) : bouton « Diffuser avec la caméra de cet appareil » seulement sur
  téléphone et tablette ; clés OBS/Larix et carte « Réglages OBS conseillés » (mêmes valeurs que
  le site, `obs_profile` de `studioBoard`) seulement sur ordinateur.
- Photo de profil (`profile_header.dart`) : « Prendre une photo » seulement si l'appareil a une
  caméra pour cela.
- Essais : `test/capabilities_test.dart` ; par défaut les essais jouent un téléphone
  (`test/flutter_test_config.dart`). 140 essais passent, `flutter analyze` propre.

- Appels (`lib/core/phone_call.dart`, `callNumber`) : le téléphone compose ; ordinateur,
  tablette et télévision montrent le numéro à recopier ou copier (urgences abeilles, fil,
  terrain, livreur, relation client, formations, équipe terrain).
- Terrain (`field_space.dart`) : une mission planifiée ne se démarre que sur le téléphone
  (règle du 05/12) ; ailleurs on suit et on termine une mission commencée.
  `canWorkOnThisDevice` lit maintenant `DeviceCaps` (une seule source).

- Télévision Android (`AndroidManifest.xml`) : l'application apparaît sur l'écran d'accueil de la
  TV (LEANBACK_LAUNCHER, bannière `drawable-xhdpi/tv_banner.png`) ; caméra, micro, GPS,
  téléphonie et écran tactile déclarés facultatifs (installable sur TV et tablette sans SIM).
  Onglets sur TV : Fil, Directs, Moi (`main.dart`, essai dans `widget_test.dart`).

**Ambiguïtés relevées (à trancher, rien n'est changé côté serveur).**
1. Lot 56 prévoyait la caméra native par WebRTC (WHIP). Or la règle 0031 du site exclut l'envoi
   WebRTC : Cloudflare ne l'enregistre pas et ne le relaie pas vers les réseaux. **Corrigé** :
   `lib/core/live_publisher.dart` envoie en RTMPS (enregistrement et relais gardés), avec deux
   moteurs approuvés par le propriétaire (10/12/2026) : HaishinKit 0.19.1 (Android, iPhone, Mac)
   puis api.video 1.2.0 (Android, iPhone) si le premier ne démarre pas ; écran
   `lib/screens/live_camera_screen.dart` (aperçu, lancer/arrêter, caméra avant/arrière, micro),
   clé lue par `studioIngest` et jamais affichée, page caméra du site en secours. Android :
   `android/build.gradle.kts` compile les modules anciens contre Android 37
   (native_device_orientation, apporté par api.video). Compilation GitHub Android passée sur la
   branche `dev-b/direct-camera`. **À essayer sur un vrai téléphone avant de publier une version.**
   iPhone/Mac : HaishinKit demande Swift Package Manager (non essayé, pas de Mac ici).
2. « Téléphone jumelé » pour scanner depuis un ordinateur : affiché comme moyen, mais l'envoi du
   code du téléphone vers l'ordinateur n'existe pas encore (demande un circuit serveur).
3. Partage d'écran pendant un direct (téléphone, tablette) : aucun des deux moteurs ne
   l'offre en Dart aujourd'hui ; à prévoir (module natif ou version suivante de HaishinKit).
4. Publiée en 0.60.0 (accord du propriétaire, 10/12/2026).

## Lot 58 — 0.61.0, session B (10/12/2026) : télévision, appels, direct natif, scan jumelé

Publiée avec l'accord du propriétaire (« oui publie la 0.61.0 »). Contient tout ce qui suit le
lot 57 : télévision Android, appels selon l'appareil, missions terrain démarrées sur le
téléphone, direct natif RTMPS (HaishinKit puis api.video), et le scan par téléphone jumelé :

- Site : migration 0175 appliquée (accord écrit du propriétaire, 10/12/2026), fonctions
  `scanPairStart`, `scanPairJoin`, `scanRelaySend`, `scanRelayPoll`, `scanPairEnd`.
- Application : module `qr` 4.0.1 approuvé par le propriétaire ; `lib/ui/qr_view.dart` (QR de la
  marque : correction H, cadre or miel, logo au centre, légende) ; `lib/core/scan_pair.dart`
  (voie serveur + canal temps réel au nom secret, chaque code reçu une seule fois, dans l'ordre).
- Ordinateur : « Jumeler mon téléphone » (scanner, préparation, entrées) → QR ; les codes du
  téléphone sont traités comme des codes tapés, avec les droits de l'ordinateur. Téléphone : le
  scanner lit le QR puis envoie ses scans (bandeau « Envoi vers votre ordinateur »).
- À essayer sur appareils réels : direct avec la caméra, jumelage téléphone ↔ ordinateur.

## Lot 59 — 0.62.0, session B (10/12/2026) : connexion d'une télévision par QR ou code

Demande du propriétaire (10/12/2026) : télécharger l'application en version télévision et se
connecter sur la TV par QR ou par code. Choix : Android/Google/Fire TV (même APK), version web TV
pour Samsung, LG, Hisense VIDAA, boutiques des marques ensuite, Apple TV et Roku plus tard ;
connexion par QR, par code et par numéro + code ; usages : membres et visiteurs, formations
payées, écran d'équipe, écran de vitrine.

- `lib/screens/tv_login.dart` :
  - `TvLoginPanel` (sur la télévision, en tête de l'écran de connexion) : `/api/tv/v1/start`,
    QR (`QrView`) + code « K7Q2-M4XB », relecture `/api/tv/v1/poll` ; confirmée → lien à usage
    unique vérifié par la télévision (`signInWithTokenHash`) : sa propre session.
  - `TvApproveScreen` (`/tv-connecter?code=`, depuis « Moi » ou le QR scanné) → `tvLoginApprove`.
  - `TvInstallScreen` (`/tv-installer`) : installation selon la marque.
- Site (lot-3a) : page `/tv`, partie Télévision sur `/application`, `src/lib/tv-login.server.ts`,
  migration 0176 appliquée (accord écrit du propriétaire, 10/12/2026), version web TV sur `/tv`
  (navigateur Hisense VIDAA, Samsung, LG… : QR + code, puis grandes tuiles à la télécommande).
- Essais : `test/tv_login_test.dart`. Publiée en 0.62.0 avec l'accord du propriétaire
  (« oui publie la 0.62.0 »).

## Lot 60 — 0.63.0, session B (10/12/2026) : norme de design sur chaque appareil

Demande du propriétaire (10/12/2026) : vérifier chaque écran pour l'administrateur et chaque
profil, sur chaque appareil ; plus de logo en double ; taille et espacement des boutons ; aucun
mot ni signe d'une autre plateforme (pas d'Android ou d'iPhone sur Windows) ; aucun mélange.

- **Contrôle permanent** `test/audit/audit_ecrans_test.dart` : 38 routes × 6 rôles (admin,
  membre, livreur, producteur, terrain, boutique) × 4 appareils (téléphone, tablette, ordinateur,
  télévision). Échoue si : erreur ou débordement, plus d'un logo, bouton de moins de 48 points,
  mot Android/iPhone/iOS/Windows/macOS/Linux/Play Store/App Store (sauf « Installer sur ma
  télévision », qui décrit les marques), icône propre à une plateforme.
  Options : `--dart-define=ROLES=admin`, `DEVICES=ordinateur`, `ROUTES=/moi,/fil`, `DETAIL=true`.
- Corrigé : textes « ce téléphone », « Android », « iPhone » remplacés par « cet appareil » (11
  textes) ; logo unique (barre latérale sur grand écran, QR sur la TV) ; débordements du Fil et
  de l'Assistante sur téléphone ; lignes de liste et boutons segmentés à 48 points minimum
  (thème commun) ; barre de rubriques d'Affichage ; icônes de téléphone neutres.
- Limite : le contrôle tourne avec un serveur simulé (listes vides) ; les écrans remplis de
  données restent à revoir sur appareils réels.

## Lot 61 — 0.64.0, session B (10/12/2026) : remboursements, e-MCF, contre-signatures, NFC

Demande du propriétaire (10/12/2026) : corriger webhooks, paiement, caisse, API comptable, écrans
pas encore natifs, portefeuille et paiement NFC. Choix : portefeuille = points et avoirs + gains à
verser + vrai portefeuille d'argent (ce dernier seulement avec un partenaire agréé BCEAO et l'avis
du juriste) ; NFC = carte CORABEILLE, téléphone contre téléphone, étiquettes des pots, cartes
bancaires plus tard ; caisse = panier et paiement, caisse de boutique, encaissement à la porte,
autres ; ordre : paiements et finances, urgences, boîtes de réception, producteurs et flotte.

- Site (lot-3a) : un débit pawaPay réel au mauvais montant n'est plus ignoré par le rappel :
  commande marquée `amount_mismatch` (file des remboursements) et administration + comptabilité
  prévenues (`prod_notify_roles`) ; `src/lib/payment-anomaly.server.ts`.
- Application : écran « Remboursements » (`/equipe/remboursements`, admin et responsable
  boutique) : dossiers à étudier / acceptés / refusés, accepter avec la faute (montant calculé par
  la base), refuser avec motif, remboursement effectué avec référence, ouvrir un dossier pour un
  débit sans dossier, preuves lues par lien court. Essais `test/refunds_test.dart` ; route ajoutée
  au contrôle des écrans.
- Factures e-MCF (`/equipe/factures`, admin et boutique) : suivi par état, mode et IFU, relance
  d'une facture en échec, envoi immédiat, vérification de la DGI (admin).
- Contre-signatures (`/equipe/contre-signatures`, admin et comptable) : signer, refuser avec
  motif ; jamais sa propre demande ; l'administrateur qui signe à la place du comptable donne un
  motif. Remboursement accepté : « Rembourser par Mobile Money » (`pawapaySend` source refund).
- Suite prévue : caisse de boutique,
  portefeuille (points, avoirs, gains), NFC, puis urgences, boîtes, producteurs et flotte.

- NFC (0.64.0, module `nfc_manager` 4.4.0 approuvé par le propriétaire) : `lib/core/nfc_reader.dart`
  lit les étiquettes NFC des pots et les cartes CORABEILLE (lien ou texte NDEF), traitées par le
  Scanner exactement comme un QR ; lecture seule, téléphone et tablette, sans effet si l'appareil
  n'a pas de NFC. Android : permission NFC, fonction NFC facultative. iPhone : texte
  `NFCReaderUsageDescription` ajouté ; il reste à ajouter le droit « NFC Tag Reading » au profil
  Apple (compte développeur). Essais `test/nfc_test.dart` ; compilation Android passée sur la
  branche `dev-b/nfc`. Publiée en 0.64.0 avec l'accord du propriétaire.

## Lot 62 — 0.65.0, session B (10/12/2026) : écrans d'équipe complétés dans l'application

Demande du propriétaire (10/12/2026) : finir les écrans d'équipe encore partiels dans l'application
(urgences, boîtes de réception, producteurs, flotte), complets sur le site. Mêmes fonctions et
mêmes règles que le site ; le serveur refait chaque contrôle.

- Urgences abeilles (`/equipe/urgences`, admin et responsable des opérations) : liste en cours /
  terminées / toutes ; fiche (lieu, photos, personne qui signale, itinéraire), type de lieu,
  intervenants proches (appeler, désigner), avancement, annuler / fausse alerte, notes, historique,
  validation de la mission (fait ou déplacement, distance). Restent sur le site : facturation,
  organismes publics, versements des apiculteurs, réglages.
- Boîtes de réception (`/equipe/boites`, rôles des boîtes) : boîtes ouvertes et nouveaux
  messages ; à traiter / en retard / traités / archivés ; recherche ; réponse, note interne,
  « Je m'en occupe », statut ; pièces jointes. Restent sur le site : réponses types, catégories,
  transfert, fichiers joints aux réponses.
- Producteurs (`/equipe/producteurs`, admin, boutique, opérations) : dossiers (valider, refuser,
  suspendre, rétablir), produits proposés (accepter avec le prix, changements, refus), relevés
  (émettre, payé avec référence, annuler). Restent sur le site : visites, dépôts, documents,
  zones, réglages.
- Livraisons et livreurs (`/equipe/livraisons`, admin, boutique, opérations) : courses (prête,
  confier, retirer, annuler), livreurs (activer, suspendre, profils à valider), alertes
  (appeler, position, traitée), versements (préparer, verser par Mobile Money, annuler). Restent
  sur le site : tarifs et réglages (déjà dans Réglages › Livraison de l'application), pièces.
- Essais `bee_staff_test`, `inbox_staff_test`, `producers_staff_test`, `fleet_staff_test` ;
  routes ajoutées au contrôle des écrans.

## Lot 63 — 0.66.0, session B (11/12/2026) : envois de fichiers dans l'application (C et D)

Demande du propriétaire (10/12/2026) : tout ce qui demande d'ajouter une photo, une vidéo ou un
fichier sur le site existe aussi dans l'application, dans l'ordre C (preuves et documents), D
(pièces jointes des discussions), puis B (médias de l'équipe) et A (publicité, communication).
Module `file_picker` approuvé. Circuit unique (`lib/core/media_upload.dart`) : choix selon
l'appareil (appareil photo seulement s'il en a un, galerie, vidéo, document PDF / Word / Excel),
type et taille vérifiés, emplacement signé demandé à la fonction du site, envoi direct, puis la
fonction d'enregistrement du site (le serveur refait chaque contrôle).

C — preuves et documents :
- terrain : photos de mission (`MissionPhotos`) ;
- livreur : pièces (identité, permis, assurance, visite technique), photo du profil public ;
- producteur : pièces (IFU, identité, attestation, autre) et contrat à accepter, vente directe
  (photo du produit + étiquette du lot, analyses en PDF ou photo), photo dans les messages ;
- urgences abeilles : photos et vidéos du signalement public, preuves de l'équipe
  d'intervention, compte rendu ;
- client : remboursements (`/remboursements`, motif + preuves), diagnostics de ruches
  (`/mes-diagnostics`, demande avec photos, rapports), « J'ai un rucher » (`/mon-rucher`,
  photos, document, position) ;
- équipe : vérification des pièces des livreurs (Livraisons › Pièces) et des producteurs
  (Producteurs › dossier › Mes documents).

D — discussions :
- commande et livraison (`lib/screens/chat_thread.dart`) : client (fiche commande), équipe
  (fiche commande), livreur (course en cours) ; photos, PDF pour la commande ;
- équipe ↔ livreurs (Livraisons › Messages), livreur → équipe (photo), producteur → équipe ;
- boîtes de réception : fichiers joints aux réponses (PDF, Word, Excel, images).

Restent sur le site (pas encore d'écran dans l'application) : photos des ruchers et des prêts du
membre, preuves des services vendus, photos du contrôle qualité à la réception, formulaire de
contact public avec pièces jointes, rapport PDF des urgences. Essais `media_upload_test`,
`chat_thread_test`, `producer_test`, `bee_test`, `bee_staff_test`, `fleet_staff_test`,
`producers_staff_test`, `inbox_staff_test`.

## Lot 64 — session B (11/12/2026, pas encore publié) : médias de l'équipe (B)

- Site (lot-3a) : `src/functions/media.functions.ts` — `mediaUploadSlot` / `mediaUploadUrl`
  (seau public « media », dossier `<compte>/<usage>/`, lien signé 10 ans comme le site ; rôles
  par usage : produit = admin, boutique ; blog, site, partenaire = admin, marketing ; événement =
  rôles de l'entité Evenement ; formation = `fm_is_staff` ; profil = tout compte), 
  `productPhotosSave` (photos d'un produit seules, liens https), `evenementsStaffList` ;
  `staffStockOverview` renvoie toutes les photos. Aucune migration.
- Application : `lib/ui/media_field.dart` (`MediaUrlField`, `MediaListEditor`,
  `ProductPhotosEditor`) ; couverture des articles et image des formations par photo ; photos des
  produits (fiche stock : ajouter, retirer, mettre en premier) ; événements (`/equipe/evenements` :
  photos, vidéos de 25 Mo, publication) ; préparation (`PrepSection` : commencer, problème avec
  photo, colis fermé avec photo) sur la fiche commande et l'écran Préparation.
- Reste du B : photos du contrôle qualité à la réception (écran de réception à créer). Ensuite A
  (publicité et communication).

## Lot 65 — 0.67.0, session A (14/12/2026) : Studio terminé ; Diffusion prise par la session A

- Studio (97 % des fonctions du site, le reste est commun) : annonce d'un direct ou d'une
  rediffusion sur les comptes de réseaux connectés (`studioAnnounce`), relais enregistrés en un
  geste (`studioAttachDestination`), clé d'un relais à renouveler collée dans l'application
  (`destinationKey`, jamais réaffichée), page Facebook en relais (`studioOutputFacebook`),
  rediffusion envoyée sur Facebook (`studioReplayFacebook`), création d'un direct de formation
  (formation + session via `trainingSessions`, accès des inscrits) ou d'événement. Fusionné sur
  la 0.66.0 de la session B (caméra native, profil OBS gardés).
- Coordination : la session A prend ensuite la **Diffusion** (/admin/diffusion : réseaux sociaux,
  publications, publicités, captures) puis le reste de la **Communication** (campagnes, annonces
  du fil, contenus du site). Relevé à jour : `docs/PARITE-NATIF.md`.

## Lot 66 — 0.68.0, session A (14/12/2026) : Diffusion sur les réseaux dans l'application

`lib/screens/staff_diffusion.dart` (`/equipe/diffusion`, module « Diffusion », admin et
responsable marketing ; le serveur refait chaque contrôle) — même contenu que /admin/diffusion :
- Publier : contenu publié de la plateforme (`socialSources`, nouveau) ou lien corabeille.com,
  texte et image proposés (`socialPrefill`, nouveau), comptes, maintenant ou programmé.
- Historique : état par réseau, chiffres (`socialPostStats`), annulation d'une programmée.
- Comptes : interrupteur général (admin), comptes connectés et déconnexion, connexion par la page
  d'autorisation du réseau (`socialConnectStart` avec `from: "app"` : l'état signé le garde, le
  retour passe par /retour-application du site qui rouvre l'application sur la Diffusion ;
  raccourci `diffusion`), par formulaire (Bluesky, Mastodon, Discord, webhook : clé de signature
  montrée une seule fois), Telegram ; liens de bio à copier.
- Automatique : publications à valider (texte modifiable ; refus avec motif), règles (créer,
  modifier, allumer), analyse immédiate.
- Campagnes payantes : brouillon, envoi pour accord, accord ou refus (admin, une autre personne),
  pause, reprise, arrêt, plafond du mois.
- Résultats : visites, inscriptions, commandes et ventes par réseau et par publication (7, 30,
  90 jours).
- Commun : `lib/ui/text_prompt.dart` (`promptText`) pour toute demande d'un texte dans une boîte :
  le champ est libéré avec la boîte (corrige les « controller utilisé après libération »).
Site (lot-3a, déployé) : `socialSources`, `socialPrefill`, `stateFromApp`, page
`/retour-application`. Essais `diffusion_test`, `diffusion-native.test.ts`.
Suite de la session A : campagnes e-mail/SMS, annonces du fil, contenus du site (Communication),
puis les rubriques les plus en retard du relevé.

## Lot 67 — 0.69.0, session A (14/12/2026) : annonces du fil et pages du site dans l'application

`lib/screens/staff_contents.dart` (`/equipe/contenus`, module « Annonces et pages du site »,
admin et marketing) : annonces du fil (liste, nouvelle annonce avec image envoyée depuis
l'appareil, lien interne + libellé ensemble, épinglée, fin ; retrait du fil) ; pages « Accueil »
et « À propos » du site (tous les champs, fondateur, valeurs, galerie, documents, publication).
Mêmes fonctions que /admin/contenus (`feedAnnouncementsAdmin`, `feedAnnounce`,
`feedAnnounceArchive`, `siteContentAdmin`, `siteContentSave`). Essai `contents_test`.

## Lot 68 — 0.70.0, session A (14/12/2026) : événements complets (lot 1 du plan unifié)

Équipe (`staff_events.dart` + `event_admin.dart`) : nouvel événement et fiche complète (type,
dates, lieu et position, lien de réunion, accès, places, statut, mis en avant, publié),
billetterie (catégories, prix, places ≥ déjà prises, numéros de place, paiement en plusieurs
fois ; billets vendus, annulation avec motif), qui peut venir (public ou membres, invités par
membre), paiement en plusieurs fois (acompte + échéances = 100 %, `ScheduleSheet` réutilisable
pour les formations), QR et horaires d'entrée (nouveau QR), contrôle des entrées (appareil qui
scanne), suppression. Contrôle des entrées : « Faire payer » à la porte quand le billet n'est pas
réglé (`DoorPaySheet` : entryPayRequest puis entryPayCheck).
Participant (`event_tickets.dart`) : billets sur la fiche d'un événement (membres seulement ou
tous, places restantes, réservation en une ou plusieurs fois), invitations personnelles d'un
membre, billet `/billet/<id ou jeton>` (QR, badge d'entrée au code changeant, paiement Mobile
Money `ui/mobile_money.dart` réutilisable, versements), « Mes billets » dans Moi, entrée par le QR
de la porte `/entree/<événement>?k=…`, invitation reçue `/invitation-evenement/<jeton>` ; liens
https de ces pages ouverts par l'application (scanner, App Links Android).
Restent communs : traductions des contenus (lot 6). Essai `events_lot_test`.

## Lot 69 — 0.71.0, session A (14/12/2026) : urgences abeilles complètes (lot 2 du plan unifié)

- `lib/screens/staff_bee_more.dart` : blocs ajoutés à la fiche équipe (`BeeAlertExtras`) : analyse par l'IA, trajet depuis l'appareil (`routeLine`), forces de l'ordre (état, annulation avec motif, numéro confirmé), secours proches prévenus par message ou appel, payeur et renvoi du lien de paiement, organisme public payeur (type de lieu, choix, envoi au référent, contestation levée), équipe d'intervention avec parts à 100 %, estimation du versement, demande de preuves.
- Signalement saisi par l'équipe (`BeeStaffReportSheet`, bouton de la liste).
- Administrateur : `BeeSettingsScreen` (réglages, forces de l'ordre, barème des versements, annuaire des secours) et `BeeBodiesScreen` (organismes, conventions, relevés envoyés ou payés avec référence, coordonnées du virement).
- Reste : la facture PDF d'un lieu public est fabriquée dans le navigateur sur le site (`bee-alert-report.js`). La fabriquer dans l'application demande un module PDF (accord du propriétaire attendu) ; d'ici là, l'envoi au référent par `beeAlertBodySend` couvre les organismes.
- Tests : `test/bee_lot2_test.dart` (5 cas).

## Lot 70 — 0.72.0, session A (14/12/2026) : factures des urgences abeilles en PDF (lieux publics et privés)

- Module `pdf` ajouté avec l'accord du propriétaire (14/12/2026). Il demande `qr` 3.x (par `barcode`) : l'application passe de `qr` 4.0.1 à `^3.0.2` et `QrView` utilise `QrCode.fromData` (même rendu).
- `lib/core/bee_report_pdf.dart` : rapport + facture, mêmes rubriques que le site (`bee-alert-report.js`), polices Atkinson Hyperlegible et logo tel quel.
- `lib/screens/bee_invoice.dart` :
  - fiche équipe, lieu public : envoi à l'adresse officielle (`beeAlertInvoicePrepare` → PDF → `beeAlertReportUpload` + dépôt signé → `beeAlertInvoiceSend`), PDF à partager, facture marquée payée (`beeAlertInvoicePaid`) ;
  - fiche équipe, lieu privé : facture ou reçu en PDF à partager ;
  - payeur, `/urgences/facture/<jeton>` (lien SMS ou WhatsApp, sans compte) : rapport, facture, paiement Mobile Money (`beeAlertInvoicePayPrepare` / `beeAlertInvoicePayConfirm`), PDF. App Link `/urgences/facture/` et lecture par `understandScan`.
- Tests : `test/bee_invoice_test.dart` (5 cas, dont un vrai PDF).

## Lot 71 — 0.73.0, session A (14/12/2026) : directs de présentation des producteurs (lot 3, première partie)

- `lib/screens/live_interact.dart` (page d'un direct) : invitation à co-animer ou à intervenir à l'écran (accepter / refuser, `liveInvitationRespond`), demande de participation et son annulation (`liveJoinRequest`), demande d'accès à un direct privé, producteur en cours de présentation avec ses produits (`current_producer` de `liveFeed`), commentaire épinglé, boutons de l'animateur ouverts dans l'application.
- `lib/screens/producer_lives.dart` (espace producteur) : invitations aux programmes (`myPrograms`, `programRespond`), passages prévus avec l'heure, lien à partager, filières (`producerBranches`, `producerBranchesSave`).
- Le site non plus ne met pas plusieurs personnes à l'image : un co-animateur accepté n'a qu'une pastille. Proposition « plateau » (salon Daily + diffusion vers l'entrée Cloudflare du direct) en attente de la décision du propriétaire.
- Tests : `test/live_cohost_test.dart` (4 cas).

## Lot 72 — 0.74.0, session A (14/12/2026) : plateau des directs (Daily, plusieurs personnes à l'image)

- Décision du propriétaire (14/12/2026) : Daily plutôt qu'un moteur hébergé par nous (LiveKit reste possible plus tard : seules les fonctions du serveur et cet écran changeraient).
- Serveur (hub 401542d) : `src/functions/stage.functions.ts` + `src/lib/live-stage.server.ts`.
  - `liveStageJoin` : rôle vérifié sur le serveur (équipe des directs = animateur ; co-animateur ou invité accepté ; producteur avec un passage dans ce direct), salon Daily privé `cb-plateau-<direct>` (10 personnes, 6 h), jeton personnel.
  - `liveStageBroadcast` (équipe des directs seulement) : start / layout / stop ; Daily envoie l'image assemblée en RTMPS dans l'entrée Cloudflare du direct (adresse et clé lues sur le serveur, jamais renvoyées). Mises en page : grille, orateur actif, une personne (`session_id` Daily), vertical.
  - Test : `src/test/plateau-directs.test.ts`.
- Application : `lib/screens/live_stage_screen.dart` (`/plateau/<direct>`), entrées : studio (« Ouvrir le plateau »), page du direct pour un co-animateur ou invité accepté, passages acceptés de l'espace producteur. Téléphone et tablette seulement (module Daily), sans renvoi vers le site.
- Coût Daily : envoi RTMP à la minute + minutes des participants (au-delà des 10 000 gratuites par mois).
- À essayer sur de vrais téléphones avec un direct de test avant le premier direct public.

## Lot 73 — 0.75.0, session A (14/12/2026) : dossier d'un producteur côté équipe (lot 3, deuxième partie)

- `lib/screens/staff_producer_dossier.dart` (ouvert depuis la liste Producteurs) : exploitation, carte, pratiques, photos, pièces (`producerFileUrl`), contrat, chiffres, visite planifiée (`producerPlanVisit`), compte rendu avec la grille « agriculture durable » (`producerRecordVisit`, texte français de référence comme le site), décision, Mobile Money (`producerAdminUpdate`), réputation (`producerReputationStaff`, `producerReviewHide`, `producerAdminRate`).
- Espace terrain : visites de producteurs à faire (`producerVisitsForTechnician`) avec itinéraire, pièces et compte rendu.
- Reste du lot 3 (prochaines versions) : dépôts et contrôle qualité, colis, messages et annonces, vérifications de la vente directe, zones et réglages (produits réservés, parrainage, conformité), espace producteur (candidature, gestion, réputation, liste d'attente), avis des clients.
- Tests : `test/producer_dossier_test.dart`.

## Lot 74 — 0.76.0, session A (14/12/2026) : dépôts, contrôle qualité et colis des producteurs (lot 3, troisième partie)

- `lib/screens/staff_producer_stock.dart` : onglet Dépôts (mouvement de dépôt ou de retour `producerRecordMove` avec quantité annoncée et reçue, invendus anciens, derniers mouvements), contrôle qualité des lignes reçues (`qualityPending`, `qualityPhotoUpload` + dépôt signé, `qualityCheck` : grille, humidité, refus motivé, photo, DLUO), historique qualité dans le dossier (`qualityHistory`), onglet Colis (contenu, code de remise, essais erronés, itinéraire).
- Onglets de l'écran Producteurs : Dossiers, Produits proposés (hors terrain), Dépôts, Colis, Relevés (finances) ; barre d'onglets défilante.
- Tests : `test/producer_stock_test.dart`.

## Lot 75 — 0.77.0, session A (14/12/2026) : messages, annonces et vérifications de la vente directe (lot 3, quatrième partie)

- `lib/screens/staff_producer_messages.dart` : onglet Messages (`producerInbox` : fils et non-lus, relu toutes les minutes ; fil d'un producteur avec `ProducerMessages(producerId:)`, même widget que l'espace producteur, `producer_id` passé à `producerThread`, `producerMessagePost`, `producerChatUpload`) et annonce à tous (`producerAnnounce`, si `can_announce`).
- `lib/screens/staff_producer_direct.dart` : onglet Vente directe (`directBoard`) : preuves et analyses à valider ou refuser avec motif, échantillon CORABEILLE (`directAnalysisAdd` avec `producer_id`), notes des clients, visites surprises (`directSpotPlan`, `directSpotRecord`).
- Tests ajoutés à `test/producer_stock_test.dart`.

## Lot 76 — 0.78.0, session A (14/12/2026) : zones et réglages des producteurs (lot 3, cinquième partie)

- `lib/screens/settings_producers_more.dart`, ajouté sous Réglages › Producteurs : produits réservés (`producerReservedGet/Save`), zones (`producerZoneBoard`, `producerZoneSettingsSave` rayon par défaut et paliers, `producerTypeSave` types/rayon/activation, `producerQuotaSave` plafonds commune/département/pays), pièces obligatoires (`producerComplianceGet/Save`), paliers de parrainage (`producerReferralSettingsGet/Save`).
- Dossier d'un producteur : conflits de zone et exception motivée (`producerZoneConflicts`, `producerZoneException`).
- Tests : `test/producer_settings_more_test.dart`.

## Lot 77 — 0.79.0, session A (14/12/2026) : espace producteur — dossier, zone, profil, réputation, parrainage (lot 3, sixième partie)

- `lib/screens/producer_onboarding.dart` :
  - dossier non vérifié (l'espace n'affiche plus les onglets avant la vérification, comme le site) : étapes, notes de l'équipe, formulaire (`producerSaveProfile`), GPS, catégories hors produits réservés (`producerReservedGet`), zone et types avec liste d'attente (`producerZoneGet`, `producerZoneSave`, `producerWaitlistJoin`), photos publiques (`mediaUploadSlot` « profile »), pièces privées (`producerSurveyUpload`, nouvelle fonction du hub 7421285, même chemin que le site), Mobile Money, contrat accepté puis `producerSubmit` ;
  - onglet Profil (vérifié) : résumé, numéro masqué, contrat, présentation et photos ;
  - accueil : réputation (`myReputation`) et parrainage (`producerReferrals`, `producerReferralCreate`, lien partagé).
- Correction : l'état « vérifié » du dossier est `verified` (les essais utilisaient `approved`).
- Tests : `test/producer_onboarding_test.dart` ; hub `src/test/producteur-pieces-natif.test.ts`.
- Reste du lot 3 : proposition et modification d'un produit (`producerProposeProduct`), onglet Gestion (stock, lots, dépenses, sites, alertes, statistiques, historique), avis des clients sur une commande.

## Lot 78 — 0.80.0, session A (14/12/2026) : proposer et corriger un produit (lot 3, septième partie)

- `lib/screens/producer_product_form.dart` : formulaire `producerProposeProduct` (nom, description, catégorie parmi les siennes, poids, dépôt ou chez soi avec quantité, prix proposé et part après commission `producerShare`, 8 photos). Ouvert par « Proposer un produit » et « Modifier » (produit proposé ou à corriger) dans l'onglet Produits.
- Hub 3a2965b : `MEDIA_PURPOSES.product` accepte aussi le rôle `producer` (photos de ses produits, dans son dossier, comme l'envoi direct du site).
- Reste du lot 3 : onglet Gestion (stock, lots, dépenses, sites, alertes, statistiques, historique), avis des clients sur une commande.

## Lot 79 — 0.81.0, session A (14/12/2026) : onglet Gestion du producteur (lot 3, huitième partie)

- `lib/screens/producer_manager.dart` (onglet « Gestion » de l'espace producteur, trois parties) :
  - Gestion (`producerManager` sur ce mois / 3 mois / l'année) : argent par mois (part CORABEILLE, autres ventes, dépenses, bénéfice), stock (vente hors CORABEILLE, perte, inventaire : `producerStockMove`), seuils d'alerte (`producerStockAlerts`, `producerStockAlertSave`), récoltes et fabrications (`producerBatchAdd`, lot automatique), dépenses (`producerExpenseAdd`, `producerExpenseCancel`), sites (`producerSiteSave`), relevé de la période en PDF à partager (module pdf) ;
  - Statistiques (`producerStats`, 3/6/12 mois : chiffres, barres par mois, meilleurs produits) ;
  - Historique (`producerHistory` : dates, recherche, filtres par famille, mêmes textes que le site).
- Tests : `test/producer_manager_test.dart`.
- Reste du lot 3 : avis des clients sur les producteurs après une commande (`orderReviewTargets`, `producerReviewAdd`).

## Lot 80 — 0.81.1, session A (14/12/2026) : avis des clients sur les producteurs — fin du lot 3

- `lib/screens/order_producer_reviews.dart`, dans le détail d'une commande livrée (« Mes commandes ») : producteurs de la commande et avis déjà donnés (`orderReviewTargets`), note de 1 à 5 et commentaire (`producerReviewAdd`), délai passé indiqué.
- Lot 3 (Producteurs) terminé : parité 38 % → 91 % ; il reste les contre-signatures et virements, traités avec le lot 7 (Finances).
- Tests : `test/order_reviews_test.dart`.

## Lot 81 — 0.82.0, session A (14/12/2026) : la gestion d'un producteur vue par l'administration

- Demande du propriétaire : voir depuis l'administration la gestion d'un producteur.
- Hub : `producerGestionStaff` (part = manager | stats | history ; administration et boutique ; lecture seule ; `prod_manager_view` appelée pour ce producteur après le contrôle du rôle) ; site : section repliable dans le dossier (`ProducerGestionStaff.jsx`).
- Application : ligne « Gestion du producteur » dans le dossier → `ProducerGestionTab(producerId:)` en lecture seule (aucun bouton d'écriture, pas d'alertes).
- À venir (accord du propriétaire le 14/12/2026, migration à faire valider) : modes de reversement par catégorie (après chaque vente, semaine, mois, seuil), compte de réception Mobile Money ou banque choisi par le producteur et verrouillé (changement sur demande écrite validée par l'administration), commission sur le prix HT, détail TVA et AIB collectées et reversées sur chaque vente et relevé.

## Lot 82 — 0.83.0, session A (14/12/2026) : caisse fiscale (étape 1) et preuve traçable des producteurs

- Base : 0177 (modes de reversement, taxes notées sur ventes et relevés), 0178 (logo du producteur, profil fiscal, mandat, barème par régime vide au départ, ajustement avec justificatif, journal fiscal) et 0179 (journal de preuve chaîné SHA-256, avant/après capturés par la base, contexte serveur, empreintes des pièces, sceau quotidien envoyé par e-mail à 00:20) appliquées avec l'accord écrit du propriétaire.
- Hub : `src/functions/fiscal.functions.ts` (fiscalHome, fiscalUploadSlot, fiscalSaveProfile, fiscalSignMandate, fiscalSubmit, producerLogoSave, fiscalFileUrl, fiscalBoard, fiscalScaleSave, fiscalReview, fiscalOverride, proofJournal, proofCheck, proofExport) ; code de confirmation au motif « producer » pour le logo, le profil fiscal et le mandat.
- Application : `producer_fiscal.dart` (logo, profil fiscal, mandat, envoi, taux, journal) dans le dossier en cours et l'onglet Profil ; `staff_producer_fiscal.dart` (onglets Fiscalité et Preuves, administrateur seulement) ; `core/proof_pdf.dart` (dossier de preuve PDF, logo tel quel).
- À venir : étape 2 (catalogue des frais de CORABEILLE), étape 3 (calcul à chaque vente, intégration des écrans de reversement de 0177), étapes 4 à 6 (versements à l'État, rapports et reçus, facture normalisée après avis du comptable).

## Lot 83 — 0.84.0, session A (14/12/2026) : frais de CORABEILLE (caisse fiscale, étape 2)

- Base : 0180 appliquée avec l'accord écrit du propriétaire (catalogue `fee_types` vide au départ, registre `producer_fees`, campagne choisie par le producteur, abonnements automatiques chaque nuit à 00:40, annulation avec motif, preuve chaînée).
- Hub : feeMine, feeSubscribe (code « producer »), feeBoard, feeTypeSave, feeCharge, feeCancel ; site : `Fees.jsx` (onglet Argent du producteur, onglet Fiscalité de l'administration).
- Application : `fees.dart` (`ProducerFeesSection` dans l'onglet Argent, `FeesAdminSection` dans l'onglet Fiscalité).
- À venir : étape 3 (calcul à chaque vente : taxes selon le profil fiscal, commission sur le HT, frais « à chaque vente », retenue des frais dus sur le relevé, écrans de reversement de 0177).

## Lot 84 — 0.85.0, session A (15/12/2026) : caisses et charges (trésorerie, fusion dans le moteur)

- Base : 0182 appliquée avec l'accord écrit du propriétaire (caisses de 0181 rattachées aux comptes « funds » du moteur 0067, doublons retirés, activités, charges en coût brut, taux à double signature).
- Hub : treasuryBoard, treasuryReceiverSave (administrateur, code « treasury »), treasuryCostSave, treasuryRatesPropose ; financeDecide choisit la décision selon le type (taux → fin_rates_decide, paie → hr_payroll_decide).
- Application : `staff_treasury.dart` (bouton « Caisses et charges » dans Finances › Comptes) ; la file « À valider » décrit taux et paie.
- À venir : rémunération et pointage (0183 appliquée : fonctions serveur et écrans).

## Lot 85 — 0.86.0, session A (15/12/2026) : rémunération, contrats, santé et cotisations

- Base : 0183 et 0184 appliquées avec l'accord écrit du propriétaire ; hub : 35 fonctions hr* (`src/functions/hr.functions.ts`), écrans du site /admin/mon-travail et /admin/personnel.
- Application : `my_work.dart` (action rapide « Mon travail » : pointage, humeur facultative, contrat avec code « hr » et PDF, fiche d'assurance et d'urgence avec accord et code, certificats, arrêts, compte de paie, feuilles ; responsable : tâches, qualité, calcul et validation) ; `staff_personnel.dart` (tuile Personnel, administrateur et comptable : équipe, feuilles et paie, cotisations et comptes des organismes, modèles de contrat, santé, réglages) ; `core/hr_ping.dart` (temps actif seulement pendant le pointage sur l'appareil, un signe par minute au plus) ; `core/contract_pdf.dart`.
- La file « À valider » des Finances décrit aussi les relevés de cotisations (décidés par hr_contrib_decide côté serveur).

## Lot 86 — 0.86.1, session A (15/12/2026) : bandeaux d'état lisibles en thème sombre

- Signalé par le propriétaire (capture Producteurs › Preuves) : fonds clairs fixes et texte blanc du thème sombre. `toneColor(context, Tone.ok|warn|bad)` dans `ui/common.dart`, appliqué aux 13 bandeaux ; test `tone_test.dart` interdit le retour d'un fond clair fixe.

## Lots 87 à 101 — 0.87.0 à 0.102.0 (16/12 au 23/12/2026)

- Voir `git log` (parité des rubriques, saisons, portefeuille…) et le tableau commun
  `corabeille-community-hub/docs/SUIVI-DEVELOPPEMENT.md`.

## Lot N4 — 0.103.0, session A (25/12/2026) : inscriptions aux événements d'organisation, attestations

- `lib/screens/org_registrations.dart` : `/mes-inscriptions` (orgMyRegistrations), `/mon-inscription/:id`
  (orgMyRegistration : programme, séance annulée barrée, lien en ligne seulement s'il est donné par le
  serveur, itinéraire, annonces et changements, paiement Mobile Money par orgParticipantPayStart, report
  avec remboursement entier par orgPostponeRefund, désinscription par orgRegistrationCancel),
  `/mes-attestations` (myAttestations : formations et événements d'organisation, QR de vérification).
- `lib/screens/org_events.dart` : onglet « Organisations » des Directs (orgEventsList, orgPublicPrograms),
  `/e/:slug` (orgProgramPublic, inscription avec le compte par orgParticipantRegister : formule, mode,
  réponses, accord), `/places-offertes/:id` (candidature par orgApply, compte obligatoire).
- Moi : tuiles « Mes inscriptions aux événements » et « Mes attestations ».
- Essais : `test/org_registrations_test.dart` (10).

## Lots N2 et N3 — 0.104.0, session A (25/12/2026) : Mon organisation, invitation, jour de l'événement

- `lib/screens/org_space.dart` : `/organisation` (orgSpace ; sans organisation, inscription par orgRegister
  avec pièces orgDocUpload + envoi signé ; avec, fiche, état, note de l'équipe et événements publiés),
  `/organisation/invitation/:jeton` (orgInvitePeek, acceptation par orgInviteAccept pour une organisation
  dirigée ou après inscription), `OrgLiveScreen` (orgLiveBoard toutes les 30 s, partage de position par
  orgLivePosition toutes les 30 s pendant la fenêtre de 3 h avant à 1 h après, orgLiveStop, annonces par
  orgSessionNotice).
- Créer ou modifier un événement reste sur tablette ou ordinateur (lot N1 à venir).
- Liens corabeille.com reconnus : /organisation/invitation/…, /e/…, /places-offertes/…, /mon-inscription/<id>,
  /membre/organisation.
- Moi : tuile « Mon organisation ». Essais : `test/org_space_test.dart` (7) ; audit des écrans sur téléphone vert.

## Lot N1 — 0.105.0, session A (25/12/2026) : espace organisation complet

- `lib/screens/org_editor.dart` : créer un événement (orgProgramSave, source « own », choix ambassadrice par
  orgProfileSave) puis l'éditeur par onglets, comme sur le site : Déroulement (orgThemes,
  orgProgramDetailsSave), Séances (orgSessionSave/Delete), Formules (orgOfferSave/Delete), Prestations si
  « CORABEILLE déroule » (orgCatalog, orgProgramServicesSet), Vitrine (orgMediaUpload + envoi signé,
  orgProgramMediaSet), Outils (orgProgramToolsSet, orgProgramUsePack), Publication (orgProgramReadiness,
  orgProgramSubmit, orgCreditPayStart + paiement Mobile Money relu sur le serveur, orgTransferSubmit,
  orgLinkClose, orgProgramCancel), Inscrits (orgParticipants, orgParticipantCancel).
- Créer et modifier : tablette ou ordinateur seulement (`orgCanEdit`, via DeviceCaps) ; sur téléphone,
  l'éditeur s'ouvre en lecture (inscrits consultables, sans désinscription).
- Mon organisation : liste de tous les événements, bouton « Créer un événement », « Corriger la fiche »
  pour le responsable (OrgRegisterForm en mode correction → orgPartnerUpdate).
- Dates saisies et envoyées à l'heure du Bénin (« +01:00 »). Aucun montant calculé ici, sauf l'estimation
  des prestations, montrée comme telle (prix du catalogue).
- Restent pour N5 : argent (séquestre, comptes de versement, versements, abonnement, pack) ; pour N6 : attestations.
- Essais : `test/org_editor_test.dart` (7).

## Lot N5 — 0.106.0, session A (25/12/2026) : argent de l'organisation

- `lib/screens/org_money.dart` : écran « Argent de l'organisation » (bouton sur la fiche dans Mon organisation) :
  comptes de versement (justificatif orgDocUpload, code par orgPayoutAccountAdd/Confirm, retrait
  orgPayoutAccountDisable, 4 derniers chiffres seulement), abonnement d'ambassadeur (orgSubscriptionStart),
  pack prépayé (orgPackStart), soutien des événements de CORABEILLE (orgSupportBoard/orgSupportStart).
  Chaque paiement : montant et référence donnés par le serveur, réglés par la feuille Mobile Money commune.
- Onglet « Argent » de l'éditeur (événements de l'organisation) : séquestre et calcul du versement (orgEscrow),
  demande de versement (orgPayoutRequest ; avance seulement pour une ambassadrice ; compte utilisable requis).
- Comme sur le site, l'argent reste accessible sur téléphone (seule la création et la modification des événements
  sont réservées à la tablette et à l'ordinateur).
- Essais : `test/org_money_test.dart` (5).

## Lot N6 — 0.107.0, session A (26/12/2026) : attestations

- `lib/screens/org_attestations.dart` : onglet « Attestations » de l'éditeur (événement de l'organisation publié
  ou clôturé, outil « Attestations » choisi). Après la dernière séance non annulée (`orgProgramEnded`) :
  liste des inscrits confirmés (orgAttestations), délivrance une par une ou à tous (orgAttestationIssue),
  retrait avec motif de 3 caractères au moins (orgAttestationRevoke). Inscrit avec paiement en attente :
  pas de délivrance. Le code de chaque attestation est montré, vérifiable sur corabeille.com/attestation/<code>.
- Essais : `test/org_attestations_test.dart` (3).

## Lot N7a — 0.108.0, session A (26/12/2026) : organisations côté équipe

- `lib/screens/staff_orgs.dart`, route `/equipe/organisations` (tuile « Organisations » de l'espace équipe,
  rôles STAFF_VIEW du serveur : admin, academic_manager, commercial_manager, marketing_manager, accountant).
  Onglets selon `can` d'orgStaffBoard (`orgStaffTabs`), le serveur revérifie chaque action.
- Organisations : invitations d'ambassadrices (orgInviteCreate, lien affiché une seule fois ; orgInviteRevoke ;
  envoi bloqué si invite_days est vide), vérification (pièces par orgDocView, lien de 2 min ; orgPartnerReview,
  refus avec motif), ambassadrice (orgAmbassadorSet, retrait avec motif), facture (orgInvoiceAllow, comptable).
- Événements : à examiner / tous ; thème nouveau (orgThemeReview), vitrine avec affiche et logo signés
  (orgMediaReview), validation (orgProgramValidate : caution facultative, prix seulement si « prix fixé par
  l'équipe »), publication (orgProgramPublish), prix des outils corrigé avec motif (orgToolOverride),
  devis relié (orgQuoteLink).
- Restent : N7b (argent, comptable), N7c (budgets de CORABEILLE, prestations, réglages, thèmes).
- Essais : `test/staff_orgs_test.dart` (5).

## Lot N7b — 0.109.0, session A (26/12/2026) : argent des organisations côté comptable

- `lib/screens/staff_org_money.dart`, onglet « Argent » de `/equipe/organisations` (droit `money` : admin,
  accountant). orgFinanceBoard : comptes de versement à vérifier (justificatif par orgDocView ;
  orgPayoutAccountReview, refus avec motif), demandes de versement (orgPayoutReview ; puis orgPayoutManual
  avec référence), remboursements de participants (orgRefundManual), soutiens à rembourser
  (corabSupportRefundApprove puis corabSupportRefundMark), virements à confirmer (orgTransferReview ; jamais
  par la personne qui a saisi la preuve), dépôt reçu (orgCreditDeposit), clôture des programmes terminés
  (orgProgramClose, référence obligatoire si le crédit restant est rendu).
- Envois Mobile Money (pawapaySend, sources org_payout, org_refund, corab_support_refund) : seulement si le
  serveur renvoie le droit `settings` (administration) ; interrupteur, plafonds, contre-signature : serveur.
- Essais : `test/staff_org_money_test.dart` (2).

## Lot N7c — 0.110.0, session A (26/12/2026) : budgets de CORABEILLE, prestations, réglages

- `lib/screens/staff_org_settings.dart`, onglets de `/equipe/organisations` selon `can` (même règle que le site) :
  « Budgets CORABEILLE » (corabBudgetSave : total = somme des postes, paliers et contreparties ;
  corabBudgetPublish, corabBudgetClose, corabBudgetCancel avec motif), « Prestations » (orgServiceSave ; kit =
  référence produit obligatoire), « Réglages » (administration : orgFeeSave, orgToolRuleSave, orgPlanSave,
  orgThemeSave, orgSettingsSave, orgMoneySettingsSave) ou « Thèmes » seuls (droit `themes`).
- Durées et seuils : seuls les champs modifiés sont envoyés (un champ absent n'est pas touché ; vidé = réglage
  vidé, l'action liée se bloque). Aucune valeur proposée d'avance. Dates saisies « AAAA-MM-JJ ».
- Site (même jour) : orgStaffBoard renvoie aussi late_cancel_fee_pct et postpone_reply_days ; avant, le
  formulaire « Durées et seuils » du site les voyait vides et un enregistrement les aurait effacés.
- Reste du lot N7 : la gestion des saisons (seasonBoard, seasonEventSave, seasonSettingsSave) — N7d.
- Essais : `test/staff_org_settings_test.dart` (5).

## Lot N7d — 0.111.0, session A (26/12/2026) : saisons et fêtes côté équipe

- `lib/screens/staff_seasons.dart`, route `/equipe/saisons` (tuile « Saisons et fêtes », rôles admin et
  marketing_manager ; le serveur refuse les autres). seasonBoard (liste, moment en cours, vœux envoyés),
  seasonEventSave (période chaque année « MM-JJ » ou dates fixes, pays, régions, public, priorité, décor :
  accent, motif, animation, accessoire, cadre, bannières ; vœu obligatoire en français s'il est activé ;
  réservé aux formules payantes des producteurs ; actif), seasonSettingsSave (deux interrupteurs :
  administration seule, `can_settings`). Valeurs de départ d'un nouveau moment : celles du site.
- Lot N7 terminé (N7a à N7d). Lots de l'application pour les organisations terminés (N1 à N7).
- Essais : `test/staff_seasons_test.dart` (3).

## 0.112.0, session A (26/12/2026) : notifications retirées du compte à la déconnexion

- `AuthService.addBeforeSignOut` / `runBeforeSignOut` (core/auth.dart) : tâches lancées juste avant la
  déconnexion, session encore valide ; 4 s au plus chacune ; un échec n'empêche jamais la déconnexion.
- `PushService` (core/push.dart) y inscrit `_forgetOnServer` : pushNativeUnregister {token} retire ce
  téléphone du compte sur le serveur, puis le jeton est détruit chez Firebase comme avant. Avant, le
  serveur ne l'oubliait qu'au prochain envoi refusé.
- Essais : test/push_test.dart (retrait envoyé avant la déconnexion ; sans réseau, déconnexion quand même).

## 0.113.0, session A (27/12/2026) : lien court des événements d'organisations

- `core/event_link.dart` : mêmes règles que le site (src/lib/canonical-host.ts) — adresse courte de la base,
  un seul niveau, mots réservés du DNS exclus. `eventLink(slug, linkMode)` donne
  `https://<adresse>.corabeille.com` si l'organisation a choisi le sous-domaine, sinon `corabeille.com/e/<adresse>`.
- Écran de publication (org_editor, onglet Publication) : le lien affiché suit ce choix.
- QR codes et liens lus (core/scan_target.dart) : `<adresse>.corabeille.com` ouvre la page `/e/<adresse>`.
- Le serveur renvoie ces sous-domaines vers `/e/<adresse>` (site, 27/12/2026) ; il faut l'entrée DNS
  `*` et la route du Worker côté Cloudflare.
- Essais : test/org_space_test.dart (liens lus), test/org_editor_test.dart (lien affiché, 2).

## 0.114.0, session A (27/12/2026) : lot 4a du plan unifié — boîtes de réception, partie message

- `screens/staff_inbox.dart`, message : réponse type (inboxTemplates, formule « Bonjour {nom}, » puis le
  texte avec {nom} remplacé, comme le site) ; « Confier à… » et « Libérer » (inboxAssignees, inboxAssign) ;
  catégorie (inboxCategories, inboxSetCategory) ; transfert vers une autre boîte avec note d'au moins
  3 caractères (mailboxChoices sans la boîte actuelle, inboxTransfer, puis retour à la liste) ; autres
  demandes de la personne (inboxPersonHistory) ; transfert affiché dans le fil.
- Liste d'une boîte : compteurs nouveaux · en cours · en retard · délai de réponse (inboxBoxCounts).
- Chaque partie se cache si l'option est éteinte côté site ou si le serveur ne répond pas.
- Reste du lot 4 (4b, réglages de l'administration) : gestion des réponses types et des catégories,
  options des boîtes (inboxFeaturesSave), fiche d'une boîte (mailboxSave), pastille des non-lus
  (inboxUnread).
- Essais : test/inbox_staff_test.dart (+7).

## Logiciels installés sur place (serveur 0248, 01/01/2027, publié en 0.151.0)

- `screens/software.dart` (`/equipe/logiciels`, lien `/admin/logiciels`) : même page que le site. softwareMine,
  softwareTicket (billet à usage unique) ; sur Windows et Ubuntu, le fichier va dans le dossier choisi, son empreinte
  SHA-256 est vérifiée (sinon il est effacé), puis il s'ouvre ou s'installe par une commande à copier. Sur téléphone et
  Mac : la page dit d'utiliser l'ordinateur. Administrateur : accès par personne (softwareAdmin, softwareAccessSet).
- `core/installed_software.dart` : version vraiment installée (registre Windows, paquets Ubuntu) ; la page propose la mise à
  jour ou dit que tout est à jour. Sur téléphone et tablette : mise à jour de l'application (UpdateTile).
- Entrées : espace équipe et espace terrain, cachées sans autorisation (softwareVisible). Essais : test/software_test.dart (10).

## 0.148.0, session Logiciels (01/01/2027) : écrans de la miellerie

- `/miellerie` (`screens/miellerie_screen.dart`, actions dans `miellerie_forms.dart`) : relier l'appareil au poste
  avec son QR, choisir son nom et taper son code, puis réception, extraction, humidité, température, mise en pot,
  fiche d'un lot, libération et blocage par la qualité. Marche sans Internet et sans compte CORABEILLE.
- `core/poste.dart` : liaison HTTPS par le Wi-Fi avec le logiciel du dépôt corabeille-production, et avec lui seul
  (exception écrite dans AGENTS.md). Une action dont la réponse s'est perdue est gardée dans le coffre puis renvoyée
  avec le même identifiant. Connexion fermée après 5 minutes sans toucher l'écran.
- Entrées : scanner de l'application (QR `cbposte:1:…`), puis tuile en haut de l'onglet Moi sur un appareil relié.
- Balances non reliées : chaque poids tapé porte son motif. Pas encore là : transvasement, étiquettes, photos,
  gestion des personnes et des tablettes.
- Essais : `test/miellerie_test.dart` (15) ; contre le vrai poste, à la main : `test_poste/` ; images : `test_apercu/`.

## 0.149.0, session Logiciels (01/01/2027) : transvasement et administration de la miellerie

- Transvasement (`TransferForm`) : plusieurs lots de vrac, poids versé proposé = tout ce qui reste ; le nouveau lot repasse en contrôle.
- `miellerie_team.dart`, administrateur seulement : code à usage unique pour une personne, QR pour relier un autre appareil, retrait d'un appareil. Demande le poste 0.3.0 (`/v1/equipe`) ; avec un poste plus ancien, l'écran dit de mettre à jour.
- Pas encore là : étiquettes, photos.

## 0.150.0, session Logiciels (01/01/2027) : photos et étiquettes internes de la miellerie

- `miellerie_photos.dart`, dans la fiche d'un lot : prendre une photo, légende facultative, agrandir. Gardées par le poste seulement, jamais effacées, 380 Ko au plus (l'image est réduite à 1 280 points avant). Demande le poste 0.4.0 ; avec un poste plus ancien, la partie « Photos » n'apparaît pas.
- Étiquettes internes (seaux, fûts) : `core/lot_label_pdf.dart` (dessin) et `miellerie_label.dart`. Feuille A4 de 8 étiquettes 105 × 74 mm, choix provisoire sans achat ; l'imprimante 104 mm du cahier s'ajoutera comme un autre `LabelSheet`. Le QR contient le code du lot ; le scanner de l'accueil et du choix d'un lot le reconnaît. Les étiquettes de vente n'existent pas encore.

## 0.152.0, session Logiciels (01/01/2027) : hygiène de la miellerie

- `miellerie_hygiene.dart` : rappel sur l'accueil, nettoyages à cocher (avec photo si demandée), liste écrite par l'administrateur (chaque jour = 12 h, semaine, mois). Le poste 0.5.0 refuse l'extraction, le transvasement et la mise en pot tant qu'un nettoyage est à faire, ou si la liste est vide. Avec un poste plus ancien, l'écran n'apparaît pas.

Même version : étiquettes de vente des pots

- `miellerie_vente.dart`. L'administrateur relie chaque format de pot à un produit de la boutique (« Produits vendus » : référence, nom, mois de conservation). Quand la qualité libère un lot de pots, le poste 0.6.0 l'annonce à `/api/etiquetage` et reçoit un numéro par pot ; la fiche du lot imprime alors la planche de `core/label_sheet_pdf.dart` (24 par feuille A4). Les étiquettes ratées sont signalées et sortent du stock.
- L'application ne parle pas à la plateforme ici : c'est le poste qui a la clé. Avec un poste plus ancien, cette partie n'apparaît pas. Une base d'essai ne reçoit jamais de vrais numéros.
- Correction de `core/label_sheet_pdf.dart` : la planche sortait sur deux colonnes, et 24 étiquettes n'en donnaient que 14 sur la feuille. Les places sont maintenant calculées (marge de 0,5 mm en haut et en bas : 8 × 37 = 296 mm). Le site garde une marge de 4,5 mm (`views/admin/LabelSheet.jsx`), à corriger de son côté.

## 0.153.0, session Logiciels (01/01/2027) : ordres de production sur la tablette

- `miellerie_orders.dart` : en haut de l'accueil de la miellerie, ce que la plateforme demande de produire (`/v1/ordres` du poste 0.7.0), les trois ordres les plus pressés d'abord. En attente (miel manquant, avec la raison), à commencer, commencé. Le bouton ouvre la mise en pot avec le format de l'ordre. Un ordre ne se refuse pas (décision du propriétaire) ; il se termine quand ses pots sont en stock.
- Avec un poste plus ancien, cette partie n'apparaît pas. Les ordres se créent sur la plateforme (`/admin/production`, demande n° 101 du site).
- Mise en stock (décision du propriétaire, 01/01/2027) : un pot entre dans le stock de la boutique quand il est étiqueté et scanné. `miellerie_scan.dart` enchaîne les pots (caméra, douchette ou numéro tapé) par `/v1/scans`, appel répétable du poste ; sans Internet, le poste garde les scans et les envoie plus tard. La fiche du lot dit combien de pots sont scannés, en stock ou refusés. Côté site : migration 0250.
- Balance reliée au poste (0.9.0, `/v1/machines`) : « Lire la balance » remplit le poids dans les formulaires de la miellerie. Le bouton est absent sans balance ou avec un poste plus ancien. Un poids corrigé à la main redevient une saisie à la main, avec sa raison.
- « Personnes et appareils » : un administrateur coupe ou rend l'accès d'une personne sur place, même sans Internet (poste 0.9.0, `/v1/equipe/coupure` et `/retour` ; décision du propriétaire, 01/01/2027). Bouton absent avec un poste plus ancien.

## Mise à jour sous Windows dans l'application (01/01/2027, version 0.153.0)

Propriétaire : « je n'arrive pas à télécharger et installer ». `lib/core/updates.dart` : sous Windows, l'application
télécharge l'installateur officiel, vérifie son empreinte publiée, le lance (`WindowsInstaller`), puis se ferme pour
libérer ses fichiers. Si Windows refuse de l'ouvrir, le navigateur prend le relais. À essayer sur un vrai ordinateur.
L'installateur n'est pas signé : Windows peut encore le bloquer (certificat de signature à décider par le propriétaire).

## Télévision reconnue et connexion réparée (01/01/2027)

Demande du propriétaire : corriger « la partie logiciel application pour les tv et la connexion ».

- Cause : l'application devinait la télévision par la taille (600 points au moins) et par la
  télécommande. Une télévision Full HD mesure 960 × 540 points et Flutter n'annonce jamais la
  télécommande : une vraie télévision était prise pour un téléphone, sans QR ni code.
- `lib/core/device.dart` : `isTelevision`, demandé une fois à Android au lancement (canal
  « corabeille/appareil », `MainActivity.kt` : mode télévision, Leanback ou Fire TV).
- `lib/screens/tv_login.dart` : QR et code côte à côte (visibles sans défiler), bouton « Nouveau
  code » choisi d'office, nouvel essai tout seul, message juste selon le refus du serveur.
- Le QR lu avec l'appareil photo du téléphone ouvre « Connecter une télévision » (`/tv`).
- Adresse à taper sur la télévision : corabeille.com/apk. Elle vient du site : mettre le site en
  ligne AVANT de publier cette version.
- Pas encore essayé sur une vraie télévision.

## 0.154.0 (01/01/2027) : télévision, code unique et accès sans compte

Propriétaire : avec un compte, un code unique est reçu avant de connecter la télévision ; sans compte, un scan suffit
pour les contenus publics ; suivi strict des appareils. Comptes d'équipe et d'administration toujours refusés.

- `tv_login.dart` : le téléphone montre l'appareil et le lieu, demande le code (`tvLoginCode`), puis confirme
  (`tvLoginApprove`, `confirm`) ; « Regarder sans compte » appelle `tvGuestApprove`.
- `tv_presence.dart` : la télévision signale sa présence au démarrage puis toutes les 5 minutes (`pulse`) ; déconnectée
  par le serveur, elle oublie le compte. Côté site : demande n° 105 et migration 0252.
- Limite : sans compte, l'application de télévision garde ses autres pages publiques (boutique, fil).
- Pas essayé sur une vraie télévision.

## 0.155.0, session Logiciels (02/01/2027) : cire et nouvelles machines de la miellerie

- Cire : réception (opercules ou vieux cadres), fonte, purification, moulage des pains. Mêmes fiches que le miel, avec
  leurs textes (`forKind`). Proposée seulement si le poste répond à `GET /v1/cire` (poste 0.11.0).
- « Lire la balance » : toutes les balances du poste. « Lire la sonde » dans la fiche Température.
- La qualité écrit son contrôle avant de libérer une cire.
- `test_poste/` : l'essai crée lui-même l'accord simulé, car le poste reste fermé sans activation.
- Essayé avec des machines simulées, pas avec de vraies machines.
