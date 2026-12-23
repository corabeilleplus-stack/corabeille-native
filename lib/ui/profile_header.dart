// En-tête du profil : photo de couverture et photo de profil, modifiables avec l'appareil photo
// ou la galerie (propriétaire, 10/12/2026 : « la partie qui permet d'ajouter sa photo de profil
// et photo de couverture »). Mêmes règles que le site (PhotoUploader) : JPEG, PNG ou WebP,
// 5 Mo au plus, envoi dans le dossier de la personne, puis profileUpdate (avatar_url /
// cover_url) que le serveur vérifie. « Retirer » enregistre une adresse vide.
import 'dart:io' show Platform;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/capabilities.dart';
import '../core/haptics.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';
import 'honeycomb.dart';
import 'season.dart' show SeasonFrame;

const _maxBytes = 5 * 1024 * 1024;

class ProfileHeader extends StatefulWidget {
  const ProfileHeader({super.key, required this.me, required this.onChanged, this.picker});
  final Me me;
  final VoidCallback onChanged;

  /// Choix de l'image (remplacé dans les essais).
  final Future<XFile?> Function(ImageSource source, {required bool cover})? picker;

  @override
  State<ProfileHeader> createState() => _ProfileHeaderState();
}

class _ProfileHeaderState extends State<ProfileHeader> {
  String? _busy; // 'avatar' ou 'cover'

  /// Android peut fermer l'application pendant que l'appareil photo est ouvert (mémoire) : au
  /// retour, la photo prise est récupérée (le choix photo/couverture est gardé sur l'appareil).
  static const _pendingKey = 'corabeille.photo.pending';
  static String? _pendingMemory;
  bool _recovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_recovered || widget.picker != null) return;
    _recovered = true;
    _recover();
  }

  Future<void> _recover() async {
    try {
      if (!Platform.isAndroid) return;
      final lost = await ImagePicker().retrieveLostData();
      final field = _pendingMemory ?? await const FlutterSecureStorage().read(key: _pendingKey);
      if (lost.isEmpty || lost.file == null || field == null || !mounted) return;
      await _upload(lost.file!, cover: field == 'cover');
    } catch (_) {
    } finally {
      await _clearPending();
    }
  }

  Future<void> _setPending(String field) async {
    _pendingMemory = field;
    if (widget.picker != null) return;
    try {
      await const FlutterSecureStorage().write(key: _pendingKey, value: field);
    } catch (_) {}
  }

  Future<void> _clearPending() async {
    _pendingMemory = null;
    if (widget.picker != null) return;
    try {
      await const FlutterSecureStorage().delete(key: _pendingKey);
    } catch (_) {}
  }

  /// Envoi d'une image choisie, puis enregistrement sur le profil.
  Future<void> _upload(XFile file, {required bool cover}) async {
    final s = S.of(context);
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxBytes) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('ph_tooBig'))));
      return;
    }
    final name = '${file.mimeType ?? ''} ${file.name} ${file.path}'.toLowerCase();
    final ext = name.contains('png') ? 'png' : name.contains('webp') ? 'webp' : 'jpg';
    final type = ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg';
    final url = await scope.auth.uploadProfilePhoto(bytes, ext: ext, contentType: type);
    await scope.api.fn('profileUpdate', {cover ? 'cover_url' : 'avatar_url': url});
  }

  Future<XFile?> _pick(ImageSource source, bool cover) {
    if (widget.picker != null) return widget.picker!(source, cover: cover);
    return ImagePicker().pickImage(
      source: source,
      maxWidth: cover ? 2048 : 1024,
      maxHeight: cover ? 1024 : 1024,
      imageQuality: 85,
      preferredCameraDevice: cover ? CameraDevice.rear : CameraDevice.front,
    );
  }

  Future<void> _edit({required bool cover}) async {
    final s = S.of(context);
    final has = cover ? widget.me.cover != null : widget.me.avatar != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(s.t(cover ? 'ph_cover' : 'ph_avatar'), style: Theme.of(context).textTheme.titleMedium)),
            if (DeviceCaps.of(context).takePhoto)
            ListTile(
              key: const Key('ph-camera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(s.t('ph_camera')),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            ListTile(
              key: const Key('ph-gallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(s.t('ph_gallery')),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            if (has)
              ListTile(
                key: const Key('ph-remove'),
                leading: const Icon(Icons.delete_outline),
                title: Text(s.t('ph_remove')),
                onTap: () => Navigator.pop(c, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final field = cover ? 'cover_url' : 'avatar_url';
    setState(() => _busy = cover ? 'cover' : 'avatar');
    try {
      if (choice == 'remove') {
        await scope.api.fn('profileUpdate', {field: ''});
      } else {
        await _setPending(cover ? 'cover' : 'avatar');
        final file = await _pick(choice == 'camera' ? ImageSource.camera : ImageSource.gallery, cover);
        await _clearPending();
        if (file == null || !mounted) return;
        await _upload(file, cover: cover);
      }
      if (mounted) Haptics.success(context);
      messenger.showSnackBar(SnackBar(content: Text(s.t(cover ? 'ph_coverSaved' : 'ph_avatarSaved'))));
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        Haptics.error(context);
        messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final me = widget.me;
    final initials = (me.fullName ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    const avatarSize = 88.0;
    return Card(
      key: const Key('me-profile'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Couverture (3:1) et photo de profil qui la chevauche.
          SizedBox(
            height: 150 + avatarSize / 2,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 150,
                  child: Semantics(
                    label: s.t('ph_cover'),
                    image: me.cover != null,
                    child: me.cover != null
                        ? Image.network(me.cover!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const _CoverFallback())
                        : const _CoverFallback(),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: _busy == 'cover'
                      ? const _Spinner()
                      : IconButton.filledTonal(
                          key: const Key('ph-edit-cover'),
                          tooltip: s.t('ph_editCover'),
                          onPressed: () => _edit(cover: true),
                          icon: const Icon(Icons.wallpaper_outlined),
                        ),
                ),
                Positioned(
                  left: 16,
                  bottom: 0,
                  child: GestureDetector(
                    onTap: () => _edit(cover: false),
                    child: Stack(
                      children: [
                        SeasonFrame(
                          size: avatarSize,
                          child: Container(
                          width: avatarSize,
                          height: avatarSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Brand.gold,
                            border: Border.all(color: Theme.of(context).colorScheme.surface, width: 3),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: me.avatar != null
                              ? Image.network(
                                  me.avatar!,
                                  fit: BoxFit.cover,
                                  semanticLabel: s.t('ph_avatar'),
                                  errorBuilder: (_, _, _) => _Initials(initials),
                                )
                              : _Initials(initials),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: _busy == 'avatar'
                              ? const _Spinner()
                              : Container(
                                  key: const Key('ph-edit-avatar'),
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(color: Brand.black, shape: BoxShape.circle),
                                  child: const Icon(Icons.photo_camera, size: 16, color: Brand.gold),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (me.fullName ?? '').trim().isEmpty ? s.t('me') : me.fullName!.trim(),
                  style: t.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(s.t('role_${me.role}'), style: t.bodyMedium?.copyWith(color: goldText(context))),
                if (me.phone != null) Text(me.phone!, style: t.bodySmall),
                if (me.email != null) Text(me.email!, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback();
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1A1405), Brand.black],
      ),
    ),
    child: Honeycomb(opacity: 0.22, child: const SizedBox.expand()),
  );
}

class _Initials extends StatelessWidget {
  const _Initials(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Center(
    child: text.isEmpty
        ? const Icon(Icons.person, size: 40, color: Brand.black)
        : Text(
            text,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Brand.black, fontWeight: FontWeight.w700),
          ),
  );
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 28,
    child: Padding(padding: EdgeInsets.all(4), child: CircularProgressIndicator(strokeWidth: 2.5)),
  );
}
