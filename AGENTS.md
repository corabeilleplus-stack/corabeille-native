## Règles du projet (propriétaire de CORABEILLE)

- Réponses et textes en français ; textes de l'application en français et en anglais (`lib/strings.dart`).
- Troisième des trois versions de CORABEILLE (web, application installée, native), jamais mélangées : ici une interface native, sans WebView ni page du site ; seules les API du serveur sont appelées (`lib/api.dart`). Les nouvelles API nécessaires sont ajoutées côté serveur dans `corabeilleplus-stack/corabeille-community-hub` (routes `/api/...`), avec contrôle de session et de rôle sur le serveur.
- Seule exception (propriétaire, 01/01/2027) : les écrans de la miellerie parlent aussi au poste local enregistré sur l'appareil, et à lui seul (`lib/core/poste.dart` : adresse de réseau local, certificat reconnu par son empreinte). Le reste de l'application n'appelle jamais ce poste.
- Le logo ne doit jamais être modifié : `assets/brand/logo.png` est une copie exacte de `public/pwa/icon-512.png` du site.
- Aucun secret dans le code, les fichiers versionnés, le journal ou la conversation : la clé de signature Android et ses mots de passe vivent uniquement dans les secrets GitHub du dépôt (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` ; clé PKCS12 : mot de passe de la clé = celui du magasin, `ANDROID_KEY_PASSWORD` inutilisé).
- Publier une version = augmenter `version:` dans pubspec.yaml. Le workflow garde son fichier `android.yml` : son numéro d'exécution sert de numéro de construction Android, qui ne doit jamais redescendre.
- Avant chaque envoi : `flutter analyze` sans problème et `flutter test` vert. Pas de réécriture d'historique (pas de force-push).
- Material : importer `package:material_ui/material_ui.dart` (Flutter ≥ 3.47 a déprécié `package:flutter/material.dart`).
