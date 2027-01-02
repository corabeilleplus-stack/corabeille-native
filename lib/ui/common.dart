// Briques communes des écrans : accès aux services, montants en F CFA, dates de Porto-Novo,
// images gardées sur l'appareil, états vide / erreur / chargement.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/auth.dart';
import '../core/cart.dart';
import '../core/display.dart';
import '../core/messages.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';

/// Services de l'application, disponibles dans tous les écrans.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.api,
    required this.auth,
    required this.cart,
    required this.messages,
    required super.child,
  });
  final Api api;
  final AuthService auth;
  final Cart cart;
  final ServerMessages messages;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) =>
      api != old.api ||
      auth != old.auth ||
      cart != old.cart ||
      messages != old.messages;
}

String fcfa(BuildContext context, int? xof) {
  if (xof == null) return '—';
  final lang = S.of(context).lang;
  return '${NumberFormat.decimalPattern(lang == 'en' ? 'en' : 'fr').format(xof)} F CFA';
}

/// Date et heure à Porto-Novo (UTC+1, sans heure d'été), comme le site.
String dateTime(BuildContext context, DateTime? d, {bool time = true}) {
  if (d == null) return '';
  final local = d.toUtc().add(const Duration(hours: 1));
  final lang = S.of(context).lang;
  final f = time ? DateFormat.yMMMMd(lang).add_Hm() : DateFormat.yMMMMd(lang);
  return f.format(local);
}

/// Message d'erreur lisible, dans la langue de la personne.
final _errorCode = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');

String errorText(BuildContext context, Object e) {
  final scope = AppScope.of(context);
  final s = S.of(context);
  if (e is ApiError && e.message != null) {
    final m = e.message!;
    // Code du serveur (« not_ready ») : phrase lisible si elle est connue.
    if (_errorCode.hasMatch(m)) return s.t(s.has('err_$m') ? 'err_$m' : (isDenied(e) ? 'rs_denied' : 'rs_error'));
    return scope.messages.tr(m);
  }
  if (e is ApiError) return s.t(isDenied(e) ? 'rs_denied' : 'rs_error');
  return s.t('offline');
}

class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.radius = 12,
  });
  final String? url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surfaceContainer;
    final placeholder = Container(
      height: height,
      width: width,
      color: bg,
      alignment: Alignment.center,
      child: const Icon(Icons.hive_outlined, color: Brand.gold),
    );
    // Économie de données : l'image ne se télécharge qu'au toucher.
    final saver = DisplayScope.maybeOf(context)?.dataSaver ?? false;
    if (url != null && saver) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: _TapToLoad(placeholder: placeholder, image: this),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url!,
              height: height,
              width: width,
              fit: fit,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}

class _TapToLoad extends StatefulWidget {
  const _TapToLoad({required this.placeholder, required this.image});
  final Widget placeholder;
  final NetImage image;
  @override
  State<_TapToLoad> createState() => _TapToLoadState();
}

class _TapToLoadState extends State<_TapToLoad> {
  bool _show = false;
  @override
  Widget build(BuildContext context) {
    final i = widget.image;
    if (_show) {
      return CachedNetworkImage(
        imageUrl: i.url!,
        height: i.height,
        width: i.width,
        fit: i.fit,
        placeholder: (_, _) => widget.placeholder,
        errorWidget: (_, _, _) => widget.placeholder,
      );
    }
    return Semantics(
      button: true,
      label: S.of(context).t('d_showImage'),
      child: GestureDetector(
        onTap: () => setState(() => _show = true),
        child: Stack(
          alignment: Alignment.center,
          children: [
            widget.placeholder,
            const Positioned(
              bottom: 6,
              child: Icon(Icons.image_outlined, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ton d'un bandeau d'état : succès, alerte, erreur. Fond adapté au thème clair ou sombre, pour
/// que le texte du thème reste lisible (incident du 15/12/2026 : fonds clairs fixes en thème
/// sombre, texte blanc illisible sur l'écran Preuves).
enum Tone { ok, warn, bad }

Color toneColor(BuildContext context, Tone tone) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (tone) {
    Tone.ok => dark ? const Color(0xFF1E3A2A) : const Color(0xFFE6F4EA),
    Tone.warn => dark ? const Color(0xFF3A3017) : const Color(0xFFFFF4DC),
    Tone.bad => dark ? const Color(0xFF3D1F1F) : const Color(0xFFFDECEA),
  };
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.hive_outlined});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 48, color: Brand.gold),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// Le serveur a refusé l'accès (compte non connecté ou droit absent).
bool isDenied(Object e) => e is ApiError && (e.status == 401 || e.status == 403);

/// Image de l'état : accès refusé, erreur annoncée par le serveur, ou connexion coupée.
IconData errorIcon(Object e) => isDenied(e)
    ? Icons.lock_outline
    : e is ApiError
        ? Icons.error_outline
        : Icons.cloud_off;

/// États « erreur », « hors connexion » et « accès refusé » de tous les écrans.
class ErrorState extends StatelessWidget {
  const ErrorState(this.error, {super.key, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final e = error;
    final text = errorText(context, e);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(errorIcon(e), size: 48),
            const SizedBox(height: 12),
            if (isDenied(e)) ...[
              Text(s.t('rs_deniedTitle'), style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 4),
            ],
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: Text(s.t('retry'))),
          ],
        ),
      ),
    );
  }
}

/// Carte d'un produit, d'une formation, d'un évènement ou d'un article.
class ItemCard extends StatelessWidget {
  const ItemCard(this.item, {super.key, required this.onTap, this.width});
  final Item item;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final subtitle = switch (item.type) {
      ContentType.produits =>
        item.inStock ? fcfa(context, item.priceXof) : s.t('outOfStock'),
      ContentType.formations =>
        item.priceXof == 0 ? s.t('free') : fcfa(context, item.priceXof),
      ContentType.evenements => [
        dateTime(context, item.startsAt, time: false),
        if (item.place != null) item.place!,
      ].where((x) => x.isNotEmpty).join(' · '),
      ContentType.articles => item.category ?? '',
    };
    return SizedBox(
      width: width,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Revue des écrans (29/12/2026) : image en 4:3 quand la place le permet ; avec un
              // texte agrandi (accessibilité), elle rétrécit au lieu que le titre ou le prix
              // sortent de la carte.
              Flexible(
                child: LayoutBuilder(
                  builder: (context, box) => SizedBox(
                    width: double.infinity,
                    height: box.maxWidth * 3 / 4,
                    child: NetImage(item.image, radius: 0, width: double.infinity, height: double.infinity),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall,
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(color: goldText(context)),
                      ),
                    ],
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


/// Le logo CORABEILLE n'apparaît qu'une fois par écran (propriétaire, 10/12/2026) : sur grand
/// écran, la barre latérale le porte déjà ; les écrans des onglets ne le répètent pas.
bool railShowsLogo(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;
