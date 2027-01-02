// Photos d'une mission terrain (0121) : le technicien en ajoute depuis l'appareil photo ou la
// galerie (fieldPhotoSlot → envoi → fieldPhotoAdd, rejouable sans doublon) ; l'équipe et le
// technicien les voient (fieldMissionPhotos, liens courts).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/ids.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import 'common.dart';
import '../theme.dart';

class MissionPhotos extends StatefulWidget {
  const MissionPhotos({super.key, required this.missionId, this.canAdd = false});
  final String missionId;
  final bool canAdd;
  @override
  State<MissionPhotos> createState() => _MissionPhotosState();
}

class _MissionPhotosState extends State<MissionPhotos> {
  List<Map<String, dynamic>> _photos = const [];
  bool _ready = true;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('fieldMissionPhotos', {'mission_id': widget.missionId}));
      if (mounted) setState(() => (_photos = jsonList(r['photos']), _ready = r['ready'] != false));
    } catch (_) {}
  }

  Future<void> _add() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/webp'}, maxBytes: 8 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final slot = jsonMap(await api.fn('fieldPhotoSlot', {'type': m.type, 'size': m.bytes.length}));
      if (slot['ready'] == false) {
        messenger.showSnackBar(SnackBar(content: Text(s.t('mp_notReady'))));
        return;
      }
      final path = await uploadToSlot(api, slot, m);
      await api.fn('fieldPhotoAdd', {
        'id': newUuid(),
        'mission_id': widget.missionId,
        'file': path,
        'taken_at': DateTime.now().toUtc().toIso8601String(),
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('up_sent'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!_ready && !widget.canAdd) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_photos.isNotEmpty)
          SizedBox(
            height: 88,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final p in _photos)
                  if ('${p['url'] ?? ''}'.startsWith('https://'))
                    Padding(
                      padding: const EdgeInsets.only(right: 6, top: 6),
                      child: InkWell(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => Dialog(child: InteractiveViewer(child: Image.network('${p['url']}'))),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.s),
                          child: Image.network('${p['url']}', width: 80, height: 80, fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(width: 80, child: Icon(Icons.broken_image_outlined))),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        if (widget.canAdd)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton.icon(
              key: Key('mp-add-${widget.missionId}'),
              onPressed: _busy ? null : _add,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_a_photo_outlined),
              label: Text(s.t('up_addPhoto')),
            ),
          ),
      ],
    );
  }
}
