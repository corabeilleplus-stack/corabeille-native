// Application native CORABEILLE (com.corabeille.app) — Android, iPhone, Windows, Mac, Linux.
// Interface native ; aucune page web du site n'est affichée ; seules les API du serveur sont
// appelées (voir lib/api.dart).
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'screens/about_screen.dart';
import 'screens/home_screen.dart';
import 'strings.dart';
import 'theme.dart';

void main() => runApp(CorabeilleApp(api: Api()));

class CorabeilleApp extends StatelessWidget {
  const CorabeilleApp({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CORABEILLE',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Shell(api: api),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.api});
  final Api api;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final pages = [HomeScreen(api: widget.api), AboutScreen(api: widget.api)];
    final destinations = [
      (Icons.home_outlined, Icons.home, s.t('home')),
      (Icons.info_outline, Icons.info, s.t('about')),
    ];
    final body = IndexedStack(index: _tab, children: pages);
    if (wide) {
      // Grand écran (ordinateur, tablette paysage) : rail à gauche, comme une application de bureau.
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            labelType: NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Image.asset('assets/brand/logo.png', width: 48, height: 48),
            ),
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          for (final d in destinations)
            NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
        ],
      ),
    );
  }
}
