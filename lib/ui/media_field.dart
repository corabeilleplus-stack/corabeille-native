// Champ « image » d'un contenu public (couverture d'article, image de formation, photo de produit,
// affiche d'événement…) : la personne choisit ou prend une photo, l'application l'envoie dans le
// seau public « media » (mediaUploadSlot puis mediaUploadUrl, mêmes règles que le site) et le lien
// remplit le champ. Le lien peut aussi être collé à la main.
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import 'common.dart';
import '../theme.dart';

const kPublicImageTypes = {'image/jpeg', 'image/png', 'image/webp'};

/// Envoie un média public pour [purpose] et renvoie son lien, ou null si la personne annule.
Future<String?> uploadPublicMedia(
  BuildContext context,
  Api api,
  String purpose, {
  Set<String> allowed = kPublicImageTypes,
  int maxBytes = 10 * 1024 * 1024,
}) async {
  final m = await pickMedia(context, allowed: allowed, maxBytes: maxBytes);
  if (m == null) return null;
  final slot = jsonMap(await api.fn('mediaUploadSlot', {'purpose': purpose, 'type': m.type, 'size': m.bytes.length}));
  final path = await uploadToSlot(api, slot, m);
  final r = jsonMap(await api.fn('mediaUploadUrl', {'path': path}));
  return '${r['file_url']}';
}

class MediaUrlField extends StatefulWidget {
  const MediaUrlField({
    super.key,
    required this.controller,
    required this.purpose,
    required this.label,
    this.maxLength = 2000,
  });
  final TextEditingController controller;
  final String purpose;
  final String label;
  final int maxLength;
  @override
  State<MediaUrlField> createState() => _MediaUrlFieldState();
}

class _MediaUrlFieldState extends State<MediaUrlField> {
  bool _busy = false;

  Future<void> _pick() async {
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final url = await uploadPublicMedia(context, api, widget.purpose);
      if (url != null && mounted) setState(() => widget.controller.text = url);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final url = widget.controller.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (url.startsWith('https://'))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.s),
              child: Image.network(url, height: 140, fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(height: 48, child: Icon(Icons.broken_image_outlined))),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                keyboardType: TextInputType.url,
                maxLength: widget.maxLength,
                decoration: InputDecoration(labelText: widget.label),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: IconButton.filledTonal(
                key: Key('media-pick-${widget.purpose}'),
                tooltip: s.t('media_pick'),
                onPressed: _busy ? null : _pick,
                icon: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_photo_alternate_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Photos d'un produit (boutique) : enregistrées par productPhotosSave (le reste de la fiche ne
/// change pas).
class ProductPhotosEditor extends StatelessWidget {
  const ProductPhotosEditor({super.key, required this.productId, required this.images, this.onSaved});
  final String productId;
  final List<String> images;
  final VoidCallback? onSaved;
  @override
  Widget build(BuildContext context) => MediaListEditor(
        purpose: 'product',
        title: S.of(context).t('pp_photos'),
        items: images,
        onSaved: onSaved,
        save: (next) => AppScope.of(context).api.fn('productPhotosSave', {'id': productId, 'images': next}),
      );
}

/// Liste de médias publics (photos ou vidéos) : ajouter (appareil photo ou fichier), retirer,
/// mettre en premier ; [save] enregistre la nouvelle liste.
class MediaListEditor extends StatefulWidget {
  const MediaListEditor({
    super.key,
    required this.purpose,
    required this.title,
    required this.items,
    required this.save,
    this.allowed = kPublicImageTypes,
    this.maxBytes = 10 * 1024 * 1024,
    this.max = 20,
    this.onSaved,
    this.keyPrefix = 'prod-photo',
  });
  final String purpose;
  final String title;
  final List<String> items;
  final Future<Object?> Function(List<String> next) save;
  final Set<String> allowed;
  final int maxBytes;
  final int max;
  final VoidCallback? onSaved;
  final String keyPrefix;
  @override
  State<MediaListEditor> createState() => _MediaListEditorState();
}

class _MediaListEditorState extends State<MediaListEditor> {
  late List<String> _images = [...widget.items];
  bool _busy = false;

  @override
  void didUpdateWidget(covariant MediaListEditor old) {
    super.didUpdateWidget(old);
    if (!_busy && old.items.join('|') != widget.items.join('|')) _images = [...widget.items];
  }

  Future<void> _save(List<String> next) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await widget.save(next);
      if (mounted) setState(() => _images = next);
      messenger.showSnackBar(SnackBar(content: Text(s.t('fl_saved'))));
      widget.onSaved?.call();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String? url;
    try {
      url = await uploadPublicMedia(context, api, widget.purpose, allowed: widget.allowed, maxBytes: widget.maxBytes);
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (url != null && mounted) await _save([..._images, url]);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, url) in _images.indexed)
              Stack(
                key: Key('${widget.keyPrefix}-$i'),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.s),
                    child: _isVideo(url)
                        ? Container(width: 104, height: 104, color: Colors.black12, child: const Icon(Icons.videocam_outlined))
                        : Image.network(url, width: 104, height: 104, fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox(width: 104, height: 104, child: Icon(Icons.broken_image_outlined))),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: PopupMenuButton<String>(
                      key: Key('${widget.keyPrefix}-menu-$i'),
                      enabled: !_busy,
                      icon: const Icon(Icons.more_vert, color: Colors.white, shadows: [Shadow(blurRadius: 4)]),
                      onSelected: (v) {
                        final next = [..._images];
                        if (v == 'first') {
                          next.insert(0, next.removeAt(i));
                        } else {
                          next.removeAt(i);
                        }
                        _save(next);
                      },
                      itemBuilder: (_) => [
                        if (i > 0) PopupMenuItem(value: 'first', child: Text(s.t('pp_first'))),
                        PopupMenuItem(value: 'remove', child: Text(s.t('pp_remove'))),
                      ],
                    ),
                  ),
                ],
              ),
            if (_images.length < widget.max)
              SizedBox(
                width: 104,
                height: 104,
                child: OutlinedButton(
                  key: Key('${widget.keyPrefix}-add'),
                  onPressed: _busy ? null : _add,
                  child: _busy
                      ? const CircularProgressIndicator()
                      : Icon(widget.allowed.any((t) => t.startsWith('video/')) ? Icons.video_call_outlined : Icons.add_a_photo_outlined),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

bool _isVideo(String url) {
  final p = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  return p.endsWith('.mp4') || p.endsWith('.webm') || p.endsWith('.mov');
}
