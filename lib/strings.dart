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
    'welcome': {'fr': 'Bienvenue chez CORABEILLE', 'en': 'Welcome to CORABEILLE'},
    'tagline': {
      'fr': 'Miel, produits de la ruche et apiculture au Bénin.',
      'en': 'Honey, hive products and beekeeping in Benin.',
    },
    'online': {'fr': 'Connecté au serveur CORABEILLE', 'en': 'Connected to the CORABEILLE server'},
    'offline': {
      'fr': 'Serveur injoignable. Vérifiez votre connexion puis tirez vers le bas pour réessayer.',
      'en': 'Server unreachable. Check your connection, then pull down to try again.',
    },
    'news': {'fr': 'Nouveautés', 'en': "What's new"},
    'newsEmpty': {'fr': 'Aucune nouveauté pour le moment.', 'en': 'Nothing new for now.'},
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
      'fr': 'Les autres espaces (boutique, formations, compte) arrivent dans les prochaines versions.',
      'en': 'The other spaces (shop, trainings, account) arrive in upcoming versions.',
    },
  };

  String t(String key) => _t[key]?[lang] ?? _t[key]?['fr'] ?? key;
}
