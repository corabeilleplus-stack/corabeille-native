// Fichiers dans les discussions (livreurs, producteurs, commandes, livraisons) : vignettes des
// photos envoyées (liens courts du serveur) et envoi d'une photo avec le message. Même circuit que
// le site : emplacement signé (fonction « …Upload »), envoi, puis message avec `files: [chemin]`.
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../theme.dart';

const kChatImageTypes = {'image/jpeg', 'image/png', 'image/webp'};

/// Vignettes des fichiers d'un message ({path, url, audio}).
class ChatFiles extends StatelessWidget {
  const ChatFiles(this.files, {super.key});
  final List<Map<String, dynamic>> files;

  @override
  Widget build(BuildContext context) {
    final images = files.where((f) => f['audio'] != true && '${f['url'] ?? ''}'.startsWith('https://')).toList();
    if (images.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final f in images)
            InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(child: InteractiveViewer(child: Image.network('${f['url']}'))),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.s),
                child: Image.network('${f['url']}', width: 120, height: 120, fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(width: 120, height: 48, child: Icon(Icons.broken_image_outlined))),
              ),
            ),
        ],
      ),
    );
  }
}

/// Demande une photo, l'envoie sur l'emplacement signé ([uploadFn] + [uploadBody]) et renvoie
/// son chemin à mettre dans `files` du message ; null si la personne annule.
Future<String?> attachChatPhoto(
  BuildContext context,
  Api api,
  String uploadFn, [
  Map<String, dynamic> uploadBody = const {},
]) async {
  final m = await pickMedia(context, allowed: kChatImageTypes, maxBytes: 10 * 1024 * 1024);
  if (m == null) return null;
  final slot = jsonMap(await api.fn(uploadFn, {...uploadBody, 'type': m.type, 'size': m.bytes.length}));
  return uploadToSlot(api, slot, m);
}
