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
              borderRadius: BorderRadius.circular(8),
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
