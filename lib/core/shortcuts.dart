// Raccourcis hors de l'application (propriétaire, 08/12/2026 : « dans les raccourcis, les barres
// ou le volet ») :
// - appui long sur l'icône (Android, iPhone) : Urgence abeilles, Scanner, Boutique, Commande
//   vocale, Panier, Mes commandes, chacun avec son icône (tool/icones_raccourcis.py) ;
// - tuile du volet des réglages rapides et widget d'écran d'accueil (Android, code Kotlin) ;
// - icône près de l'horloge sur ordinateur (Windows, Mac, Linux) avec le même menu.
// Tous ouvrent une page par le lien interne com.corabeille.app://open/(page).
import 'dart:async';
import 'dart:io' show Platform, exit;

import 'package:app_links/app_links.dart';
import 'package:flutter/widgets.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'scan_target.dart';

/// Pages ouvrables par un raccourci (rien d'autre : un lien ne peut pas déclencher d'action).
const kShortcutPages = {
  'urgence': '/urgence',
  'boutique': '/boutique',
  'panier': '/panier',
  'commandes': '/commandes',
  'directs': '/directs',
  'moi': '/moi',
  'fil': '/fil',
  // Retour après la connexion d'un réseau social (page /retour-application du site).
  'diffusion': '/equipe/diffusion',
  // Commande vocale (appui long sur l'icône, bulle sur tout le téléphone) : écoute aussitôt.
  'voix': '/voix',
  // Scanner (widget, appui long, bulle) : caméra ouverte aussitôt.
  'scanner': '/scanner',
};
// com.corabeille.app://open/retour (bouton de la page de gestion après la connexion de l'équipe)
// ramène seulement l'application au premier plan : aucune page n'est ouverte.

/// Page interne pour un lien com.corabeille.app://open/(page), ou null.
String? routeForLink(Uri uri) {
  // Lien https://corabeille.com/… ouvert par l'application (QR lu avec l'appareil photo du
  // téléphone, lien touché ailleurs) : même lecture que le scanner de l'application.
  if ((uri.scheme == 'https' || uri.scheme == 'http') &&
      (uri.host == 'corabeille.com' || uri.host == 'www.corabeille.com')) {
    final t = understandScan(uri.toString());
    return t.kind == ScanKind.route ? t.value : null;
  }
  if (uri.scheme != 'com.corabeille.app' || uri.host != 'open') return null;
  final page = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
  return kShortcutPages[page];
}

bool get _isMobile {
  try {
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
}

bool get _isDesktop {
  try {
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  } catch (_) {
    return false;
  }
}

class AppShortcuts {
  AppShortcuts(this.open, {required this.fr});

  /// Ouvre une page de l'application.
  final void Function(String route) open;
  final bool fr;
  StreamSubscription<Uri>? _links;
  TrayIcon? _tray; // gardée : sinon l'icône disparaît
  final _menuItems = <MenuItem>[];

  String _l(String f, String e) => fr ? f : e;

  Future<void> start() async {
    // Liens internes (tuile, widget, raccourcis).
    try {
      final links = AppLinks();
      final first = await links.getInitialLink();
      final r = first == null ? null : routeForLink(first);
      if (r != null) open(r);
      _links = links.uriLinkStream.listen((u) {
        final r = routeForLink(u);
        if (r != null) open(r);
      });
    } catch (_) {}

    if (_isMobile) {
      try {
        const qa = QuickActions();
        await qa.initialize((type) {
          final r = kShortcutPages[type];
          if (r != null) open(r);
        });
        await qa.setShortcutItems([
          ShortcutItem(
            type: 'urgence',
            localizedTitle: _l('Urgence abeilles', 'Bee emergency'),
            icon: 'ic_sc_urgence',
          ),
          ShortcutItem(
            type: 'scanner',
            localizedTitle: _l('Scanner un code', 'Scan a code'),
            icon: 'ic_sc_scanner',
          ),
          ShortcutItem(
            type: 'boutique',
            localizedTitle: _l('Boutique', 'Shop'),
            icon: 'ic_sc_boutique',
          ),
          ShortcutItem(
            type: 'voix',
            localizedTitle: _l('Commande vocale', 'Voice command'),
            icon: 'ic_sc_voix',
          ),
          ShortcutItem(
            type: 'panier',
            localizedTitle: _l('Panier', 'Cart'),
            icon: 'ic_sc_panier',
          ),
          ShortcutItem(
            type: 'commandes',
            localizedTitle: _l('Mes commandes', 'My orders'),
            icon: 'ic_sc_commandes',
          ),
        ]);
      } catch (_) {}
    }

    if (_isDesktop) {
      try {
        final tray = TrayIcon.create();
        if (tray == null) return;
        _tray = tray;
        tray.icon = ImageAsset.fromAsset(
          Platform.isWindows
              ? 'assets/brand/tray.ico'
              : 'assets/brand/logo.png',
        );
        tray.setTooltip('CORABEILLE');
        final menu = Menu.create();
        if (menu == null) return;
        void add(String key, String label) {
          final item = MenuItem.createWithLabelAndType(
            label,
            MenuItemType.normal,
          );
          if (item == null) return;
          item.addListener((event) {
            if (event is MenuItemClickedEvent) _clicked(key);
          });
          _menuItems.add(item);
          menu.addItem(item);
        }

        add('fil', _l('Ouvrir CORABEILLE', 'Open CORABEILLE'));
        menu.addSeparator();
        add('urgence', _l('Urgence abeilles', 'Bee emergency'));
        add('boutique', _l('Boutique', 'Shop'));
        add('panier', _l('Panier', 'Cart'));
        add('commandes', _l('Mes commandes', 'My orders'));
        menu.addSeparator();
        add('quitter', _l('Quitter', 'Quit'));
        tray.setContextMenu(menu);
        tray.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
        tray.addListener((event) {
          if (event is TrayIconClickedEvent) _front();
        });
        tray.setVisible(true);
      } catch (_) {}
    }
  }

  /// Ramène la fenêtre de l'application au premier plan.
  void _front() {
    try {
      final w = WindowManager.instance.getCurrent();
      w?.show();
      w?.focus();
    } catch (_) {}
  }

  void _clicked(String key) {
    if (key == 'quitter') exit(0);
    final r = kShortcutPages[key];
    if (r != null) {
      _front();
      open(r);
    }
  }

  void dispose() {
    _links?.cancel();
    try {
      _tray?.dispose();
    } catch (_) {}
  }
}

/// Langue des raccourcis : celle de l'appareil.
bool deviceIsFrench() =>
    WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';
