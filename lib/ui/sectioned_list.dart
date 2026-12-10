// Pages de réglages et de travail organisées en sections (propriétaire, 10/12/2026 :
// « réorganisation de toutes les pages et paramètres de l'administration »).
// Les enfants sont découpés en sections à chaque séparateur (Divider) ; chaque section devient
// une carte. Téléphone : une colonne. Tablette et ordinateur (≥ 900 points) : deux colonnes
// équilibrées (les sections les plus longues se répartissent de part et d'autre), au lieu de
// champs étirés sur toute la largeur.
import 'package:material_ui/material_ui.dart';

import 'dashboard.dart' show SectionTitle;

class SectionedList extends StatelessWidget {
  const SectionedList({
    super.key,
    required this.children,
    this.twoColumnsFrom = 900,
    this.splitOnTitles = false,
  });
  final List<Widget> children;
  final double twoColumnsFrom;

  /// Pages de détail : une nouvelle section commence aussi à chaque titre (SectionTitle ou
  /// texte au style « titleMedium »).
  final bool splitOnTitles;

  List<List<Widget>> _sections(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    bool isTitle(Widget c) => splitOnTitles && (c is SectionTitle || (c is Text && c.style == title));
    final out = <List<Widget>>[[]];
    for (final c in children) {
      if (isTitle(c) && out.last.any((w) => w is! SizedBox)) {
        out.add([c]);
      } else if (c is Divider) {
        if (out.last.isNotEmpty) out.add([]);
      } else if (!(c is SizedBox && c.child == null && (c.width == null || c.width == 0))) {
        // Les espaces verticaux seuls sont remplacés par l'espacement des cartes.
        out.last.add(c);
      } else if (out.last.isNotEmpty) {
        out.last.add(c);
      }
    }
    return [for (final s in out) if (s.any((w) => w is! SizedBox)) s];
  }

  bool _isTitle(BuildContext context, Widget w) {
    final t = Theme.of(context).textTheme;
    return w is SectionTitle || (w is Text && (w.style == t.titleMedium || w.style == t.titleSmall));
  }

  Widget _card(BuildContext context, List<Widget> items) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            // Petit espace entre deux éléments (champs, interrupteurs) ; un peu plus sous un titre.
            if (i > 0 && items[i] is! SizedBox && items[i - 1] is! SizedBox)
              SizedBox(height: _isTitle(context, items[i - 1]) ? 10 : 6),
            items[i],
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final sections = _sections(context);
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < twoColumnsFrom || sections.length < 2) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
            children: [for (final s in sections) _card(context, s)],
          );
        }
        // Répartition équilibrée : chaque section va dans la colonne la moins chargée.
        final left = <Widget>[], right = <Widget>[];
        var lw = 0, rw = 0;
        for (final s in sections) {
          final w = s.length;
          if (lw <= rw) {
            left.add(_card(context, s));
            lw += w;
          } else {
            right.add(_card(context, s));
            rw += w;
          }
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
              ],
            ),
          ],
        );
      },
    );
  }
}
