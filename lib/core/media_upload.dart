// Ajouter une photo, une vidéo ou un document depuis l'application (propriétaire, 10/12/2026 :
// tout ce qui demande un fichier sur le site existe aussi dans l'application). Un seul outil pour
// tous les écrans : choix selon l'appareil (appareil photo seulement s'il en a un, galerie,
// vidéo, document PDF), contrôle du type et de la taille, puis envoi sur l'emplacement signé
// donné par le serveur (le fichier ne passe jamais par l'application ni par un tiers). Le serveur
// revérifie le fichier et l'enregistre avec ses propres règles.
import 'dart:typed_data' show Uint8List;

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../strings.dart';
import 'capabilities.dart';

class PickedMedia {
  const PickedMedia(this.bytes, this.name, this.type);
  final Uint8List bytes;
  final String name;

  /// Type MIME (image/jpeg, image/png, image/webp, video/mp4, application/pdf…).
  final String type;
  bool get isImage => type.startsWith('image/');
  bool get isVideo => type.startsWith('video/');
}

/// Type MIME d'après l'extension du nom de fichier.
String mimeOf(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.mp4')) return 'video/mp4';
  if (n.endsWith('.mov')) return 'video/quicktime';
  if (n.endsWith('.webm')) return 'video/webm';
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.docx')) return kDocx;
  if (n.endsWith('.xlsx')) return kXlsx;
  return 'application/octet-stream';
}

const kDocx = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const kXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const _docExt = {'application/pdf': 'pdf', kDocx: 'docx', kXlsx: 'xlsx'};

enum _Source { camera, gallery, video, cameraVideo, document }

/// Essais : choix simulé (aucune fenêtre système).
@visibleForTesting
Future<PickedMedia?> Function(Set<String> allowed)? debugPickMedia;

/// Demande un fichier à la personne. [allowed] : types acceptés par le serveur pour cet usage.
/// Renvoie null si elle annule, ou affiche un message si le fichier ne convient pas.
Future<PickedMedia?> pickMedia(
  BuildContext context, {
  required Set<String> allowed,
  int maxBytes = 10 * 1024 * 1024,
}) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final caps = DeviceCaps.of(context);
  final images = allowed.any((t) => t.startsWith('image/'));
  final videos = allowed.any((t) => t.startsWith('video/'));
  final docExt = [for (final t in allowed) ?_docExt[t]];
  final docs = docExt.isNotEmpty;
  PickedMedia? picked;
  final testPick = debugPickMedia;
  if (testPick != null) {
    picked = await testPick(allowed);
  } else {
    final sources = <_Source>[
      if (images && caps.takePhoto) _Source.camera,
      if (images) _Source.gallery,
      if (videos && caps.takePhoto) _Source.cameraVideo,
      if (videos) _Source.video,
      if (docs) _Source.document,
    ];
    if (sources.isEmpty) return null;
    final source = sources.length == 1
        ? sources.first
        : await showModalBottomSheet<_Source>(
            context: context,
            builder: (sheet) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final src in sources)
                    ListTile(
                      key: Key('pick-${src.name}'),
                      leading: Icon(switch (src) {
                        _Source.camera => Icons.photo_camera_outlined,
                        _Source.gallery => Icons.photo_library_outlined,
                        _Source.cameraVideo => Icons.videocam_outlined,
                        _Source.video => Icons.video_library_outlined,
                        _Source.document => Icons.picture_as_pdf_outlined,
                      }),
                      title: Text(s.t('pick_${src.name}')),
                      onTap: () => Navigator.pop(sheet, src),
                    ),
                ],
              ),
            ),
          );
    if (source == null) return null;
    try {
      switch (source) {
        case _Source.camera:
        case _Source.gallery:
          final x = await ImagePicker().pickImage(
            source: source == _Source.camera ? ImageSource.camera : ImageSource.gallery,
            imageQuality: 85,
            maxWidth: 2400,
          );
          if (x != null) picked = PickedMedia(await x.readAsBytes(), x.name, mimeOf(x.name));
        case _Source.cameraVideo:
        case _Source.video:
          final x = await ImagePicker().pickVideo(
            source: source == _Source.cameraVideo ? ImageSource.camera : ImageSource.gallery,
            maxDuration: const Duration(minutes: 2),
          );
          if (x != null) picked = PickedMedia(await x.readAsBytes(), x.name, mimeOf(x.name));
        case _Source.document:
          final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: docExt);
          if (files.isNotEmpty) {
            final f = files.first;
            picked = PickedMedia(await f.readAsBytes(), f.name, mimeOf(f.name));
          }
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('pick_failed'))));
      return null;
    }
  }
  if (picked == null) return null;
  // L'appareil photo donne parfois du PNG ou du HEIC : JPEG demandé, sinon refus clair.
  if (!allowed.contains(picked.type)) {
    messenger.showSnackBar(SnackBar(content: Text(s.t('pick_badType'))));
    return null;
  }
  if (picked.bytes.length > maxBytes) {
    messenger.showSnackBar(SnackBar(content: Text(s.t('pick_tooBig', {'mb': '${maxBytes ~/ (1024 * 1024)}'}))));
    return null;
  }
  return picked;
}

/// Envoie le fichier sur l'emplacement signé renvoyé par une fonction du serveur
/// (`bucket`, `path`, `token`) et renvoie le chemin à enregistrer.
Future<String> uploadToSlot(Api api, Map<String, dynamic> slot, PickedMedia m) async {
  await api.uploadSigned(
    bucket: '${slot['bucket']}',
    path: '${slot['path']}',
    token: '${slot['token']}',
    bytes: m.bytes,
    contentType: m.type,
  );
  return '${slot['path']}';
}
