# CORABEILLE — application native

Application native de CORABEILLE (`com.corabeille.app`), écrite en Flutter, pour Android,
iPhone/iPad, Windows, Mac et Linux.

- Interface entièrement native : elle n'affiche **aucune page web** du site.
- Elle n'appelle que les **API du serveur** `https://corabeille.com` (voir `lib/api.dart`).
- Logo officiel inchangé (`assets/brand/logo.png`, copie exacte de l'icône du site) ; couleurs et
  polices de la charte (`lib/theme.dart`, Playfair Display et Inter, licences OFL dans
  `assets/fonts`).

## Télécharger l'APK

Onglet **Actions** › dernière exécution « APK Android » réussie › **Artifacts** ›
`CORABEILLE-android-…`. Un fichier se terminant par `-TEST.apk` est signé avec la clé de test :
il sert aux essais, ne le distribuez pas.

## Développer

```sh
flutter pub get
flutter analyze && flutter test
flutter run                      # appareil branché ou émulateur
flutter build apk --release      # APK
```

Régénérer les icônes après un changement du logo officiel : `dart run flutter_launcher_icons`.
