// Miellerie : photos d'un lot, gardées par le poste seulement. Elles ne s'effacent pas.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/reason_dialog.dart';
import 'miellerie_forms.dart';

/// Le poste accepte 512 Ko par demande ; en base 64, une image prend un tiers de plus.
const _kMaxBytes = 380000;

/// Vrai si l'appareil sait prendre une photo ; sinon on choisit un fichier.
bool get posteCamera => ImagePicker().supportsImageSource(ImageSource.camera);

@visibleForTesting
Future<Uint8List?> Function()? debugPickPhoto;

/// Photo acceptée par le poste, ou null (rien de choisi, ou refus déjà expliqué à l'écran).
Future<Uint8List?> pickPostePhoto(BuildContext context) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final Uint8List? bytes;
  try {
    if (debugPickPhoto case final pick?) {
      bytes = await pick();
    } else {
      final x = await ImagePicker().pickImage(
        source: posteCamera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 65,
        maxWidth: 1280,
        maxHeight: 1280,
      );
      bytes = await x?.readAsBytes();
    }
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(s.t('pick_failed'))));
    return null;
  }
  if (bytes == null) return null;
  poste.touch();
  if (bytes.length > _kMaxBytes || bytes.length < 3 || bytes[0] != 0xff || bytes[1] != 0xd8 || bytes[2] != 0xff) {
    messenger.showSnackBar(SnackBar(content: Text(s.t('mi_photoBad'))));
    return null;
  }
  return bytes;
}

class LotPhotos extends StatefulWidget {
  const LotPhotos({super.key, required this.lot, required this.photos, required this.canAdd, required this.onAdded});
  final String lot;
  final List<Map<String, dynamic>> photos;
  final bool canAdd;
  final Future<void> Function() onAdded;

  @override
  State<LotPhotos> createState() => _LotPhotosState();
}

class _LotPhotosState extends State<LotPhotos> {
  bool _busy = false;

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _add() async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      final bytes = await pickPostePhoto(context);
      if (bytes == null || !mounted) return;
      final note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(
          title: s.t('mi_photos'),
          optional: true,
          label: s.t('mi_photoNote'),
          okLabel: s.t('mi_save'),
          keyPrefix: 'mi',
        ),
      );
      if (note == null || !mounted) return;
      // Le poste ne garde qu'une fois la même photo : la renvoyer est sans danger.
      await poste.ask('/v1/photos', {'lot': widget.lot, 'image': base64Encode(bytes), if (note.isNotEmpty) 'legende': note});
      if (!mounted) return;
      Haptics.success(context);
      _say(s.t('mi_photoSaved'));
      await widget.onAdded();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      _say(posteError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Map<String, dynamic> photo) async {
    setState(() => _busy = true);
    try {
      final bytes = base64Decode('${(await poste.get('/v1/photos/${photo['id']}'))['image']}');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: photo['legende'] == null ? null : Text('${photo['legende']}'),
          content: Image.memory(
            bytes,
            key: const Key('mi-photo-big'),
            semanticLabel: '${photo['legende'] ?? S.of(c).t('mi_photoUntitled')}',
          ),
          actions: [FilledButton(key: const Key('mi-ok'), onPressed: () => Navigator.pop(c), child: Text(S.of(c).t('close')))],
        ),
      );
    } catch (e) {
      if (mounted) _say(posteError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(s.t('mi_photos'), style: Theme.of(context).textTheme.titleMedium),
        if (widget.photos.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(s.t('mi_noPhotos'))),
        for (final p in widget.photos)
          ListTile(
            key: Key('mi-photo-${p['id']}'),
            contentPadding: EdgeInsets.zero,
            enabled: !_busy,
            leading: const Icon(Icons.photo_outlined, color: Brand.gold),
            title: Text('${p['legende'] ?? s.t('mi_photoUntitled')}'),
            subtitle: Text('${p['par']} · ${dateTime(context, DateTime.fromMillisecondsSinceEpoch(asInt(p['au']) * 1000))}'),
            onTap: () => _open(p),
          ),
        if (widget.canAdd)
          OutlinedButton.icon(
            key: const Key('mi-photo-add'),
            onPressed: _busy ? null : _add,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(s.t(posteCamera ? 'mi_addPhoto' : 'mi_pickPhoto')),
          ),
      ],
    );
  }
}
