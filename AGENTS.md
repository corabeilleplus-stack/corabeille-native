## Règles du projet (propriétaire de CORABEILLE)

- Réponses et textes en français ; textes de l'application en français et en anglais (`lib/strings.dart`).
- Troisième des trois versions de CORABEILLE (web, application installée, native), jamais mélangées : ici une interface native, sans WebView ni page du site ; seules les API du serveur sont appelées (`lib/api.dart`). Les nouvelles API nécessaires sont ajoutées côté serveur dans `corabeilleplus-stack/corabeille-community-hub` (routes `/api/...`), avec contrôle de session et de rôle sur le serveur.
- Le logo ne doit jamais être modifié : `assets/brand/logo.png` est une copie exacte de `public/pwa/icon-512.png` du site.
- Aucun secret dans le code, les fichiers versionnés, le journal ou la conversation : la clé de signature Android et ses mots de passe vivent uniquement dans les secrets GitHub du dépôt (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`).
- Avant chaque envoi : `flutter analyze` sans problème et `flutter test` vert. Pas de réécriture d'historique (pas de force-push).
- Material : importer `package:material_ui/material_ui.dart` (Flutter ≥ 3.47 a déprécié `package:flutter/material.dart`).
