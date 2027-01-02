// Briques d'organisation des écrans (propriétaire, 10/12/2026 : « cartes pour les données
// importantes, grilles pour les modules, listes compactes pour les réglages »).
// - KpiGrid : petites cartes de chiffres, 2 colonnes sur téléphone, 4 sur tablette et ordinateur.
// - ModuleGrid / ModuleTile : grandes tuiles des espaces de travail (icône, nom, état, pastille).
// - ActionGrid : actions rapides (2 × 2 sur téléphone, une ligne sur grand écran).
// - ListGroup : liste groupée compacte façon réglages iOS/Android (titre de section, lignes
//   serrées séparées d'un filet, une seule carte par groupe).
// Toutes les valeurs affichées viennent du serveur ; rien n'est inventé.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Nombre de colonnes selon la largeur réellement disponible (et non l'appareil supposé).
int columnsFor(double width, {int phone = 2, int tablet = 3, int desktop = 4}) {
  if (width >= 1000) return desktop;
  if (width >= 600) return tablet;
  return phone;
}

/// Titre de section sobre (casse normale, filet doré court).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        children: [
          Expanded(child: Text(text, style: t.titleMedium)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Grille régulière : [columns] colonnes, enfants de même largeur, hauteur libre.
class SimpleGrid extends StatelessWidget {
  const SimpleGrid({
    super.key,
    required this.columns,
    required this.children,
    this.gap = 10,
    this.equalHeight = true,
  });
  final int columns;

  /// Cellules d'une même ligne à la même hauteur (cartes simples seulement : pas de ListTile).
  final bool equalHeight;
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final cells = <Widget>[];
      for (var j = 0; j < columns; j++) {
        if (j > 0) cells.add(SizedBox(width: gap));
        final k = i + j;
        cells.add(Expanded(child: k < children.length ? children[k] : const SizedBox.shrink()));
      }
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      rows.add(
        equalHeight
            ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells))
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class Kpi {
  const Kpi({required this.id, required this.label, required this.value, required this.icon, this.urgent = false, this.onTap});
  final String id;
  final String label;
  final String value;
  final IconData icon;

  /// Demande une action (bord doré, pastille) : à traiter, à examiner, alertes.
  final bool urgent;
  final VoidCallback? onTap;
}

class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.items});
  final List<Kpi> items;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => SimpleGrid(
      columns: columnsFor(c.maxWidth, phone: 2, tablet: 4, desktop: 4),
      children: [for (final k in items) KpiCard(k)],
    ),
  );
}

class KpiCard extends StatelessWidget {
  const KpiCard(this.k, {super.key});
  final Kpi k;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Material(
      key: Key('pulse-${k.id}'),
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.l),
        side: BorderSide(
          color: k.urgent ? Brand.gold : cs.outlineVariant,
          width: k.urgent ? 1.4 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: k.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Icon(k.icon, size: 20, color: k.urgent ? goldText(context) : cs.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(k.value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    Text(k.label, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ModuleTile extends StatelessWidget {
  const ModuleTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.status,
    this.badge = 0,
  });
  final IconData icon;
  final String label;
  final String? status;

  /// Nombre d'éléments en attente dans ce module (0 : pas de pastille).
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.l),
        side: BorderSide(color: cs.outlineVariant, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Brand.gold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(Radii.m),
                    ),
                    child: Icon(icon, color: goldText(context), size: 22),
                  ),
                  const Spacer(),
                  if (badge > 0) CountBadge(badge),
                ],
              ),
              const SizedBox(height: 10),
              Text(label, style: t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (status != null) ...[
                const SizedBox(height: 2),
                Text(status!, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 26),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: n > 0 ? Brand.gold : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(Radii.m),
    ),
    child: Text(
      n > 99 ? '99+' : '$n',
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.black, fontSize: 13),
    ),
  );
}

class QuickAction {
  const QuickAction({required this.id, required this.icon, required this.label, required this.onTap});
  final String id;
  final IconData icon;
  final String label;
  /// Null : action momentanément indisponible (bouton grisé).
  final VoidCallback? onTap;
}

class ActionGrid extends StatelessWidget {
  const ActionGrid({super.key, required this.actions});
  final List<QuickAction> actions;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => SimpleGrid(
      columns: c.maxWidth >= 600 ? 4 : 2,
      gap: 8,
      children: [
        for (final a in actions)
          FilledButton.tonalIcon(
            key: Key('quick-${a.id}'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              alignment: Alignment.centerLeft,
              textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            onPressed: a.onTap,
            icon: Icon(a.icon, size: 20),
            label: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
    ),
  );
}

/// Liste groupée compacte : un titre, puis des lignes serrées dans une seule carte.
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, this.title, required this.children, this.footer});
  final String? title;
  final List<Widget> children;
  final String? footer;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (final c in children) {
      if (rows.isNotEmpty) rows.add(Divider(height: 1, indent: 56, color: cs.outlineVariant.withValues(alpha: 0.6)));
      rows.add(c);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            child: Text(title!, style: t.labelLarge?.copyWith(color: goldText(context), letterSpacing: 0.3)),
          ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(children: rows),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(footer!, style: t.bodySmall),
          ),
      ],
    );
  }
}

/// Ligne compacte d'une liste groupée (48 points au lieu de près de 100).
class CompactTile extends StatelessWidget {
  const CompactTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    visualDensity: VisualDensity.compact,
    minVerticalPadding: 6,
    // Cible tactile d'au moins 48 points (norme du propriétaire, 10/12/2026).
    minTileHeight: 48,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: Icon(icon, color: goldText(context), size: 22),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right, size: 20)),
    onTap: onTap,
  );
}

/// Liste d'éléments (commandes, produits, contacts…) : une liste groupée compacte sur
/// téléphone ; sur tablette et ordinateur (≥ 900 points), deux colonnes côte à côte (moitié du
/// défilement). L'ordre de lecture reste celui de la liste (colonne de gauche, puis de droite).
class AdaptiveListGroup extends StatelessWidget {
  const AdaptiveListGroup({super.key, required this.children, this.title});
  final List<Widget> children;
  final String? title;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < 900 || children.length < 4) return ListGroup(title: title, children: children);
      final half = (children.length + 1) ~/ 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ListGroup(title: title, children: const []).titleOnly(context),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ListGroup(children: children.sublist(0, half))),
              const SizedBox(width: 12),
              Expanded(child: ListGroup(children: children.sublist(half))),
            ],
          ),
        ],
      );
    },
  );
}

extension on ListGroup {
  Widget titleOnly(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
    child: Text(title!, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: goldText(context))),
  );
}

/// Cartes riches (avec boutons) : une colonne sur téléphone, deux colonnes à partir de 900 points.
class AdaptiveCards extends StatelessWidget {
  const AdaptiveCards({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 900
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final w in children) Padding(padding: const EdgeInsets.only(bottom: 8), child: w)],
          )
        : SimpleGrid(columns: 2, equalHeight: false, children: children),
  );
}
