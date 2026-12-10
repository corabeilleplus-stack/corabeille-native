// Fonds vidéo réalistes de la marque (mêmes films que le site : public/media/fonds) — coulée de
// miel, pollen doré, savane du matin, alvéoles dans la lumière. Muets, en boucle, sous un voile
// sombre pour la lisibilité. Image fixe du même film : pendant le chargement, en mouvement
// réduit, en économie de données, dans les essais et sur les systèmes sans lecteur vidéo.
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'hive_art.dart' show stillMotion;

enum BrandFilm {
  honey('FV-04_coulee-miel'),
  pollen('FV-02_pollen-nuit'),
  savanna('FV-05_savane-matin'),
  comb('FV-01_alveoles-lumiere');

  const BrandFilm(this.file);
  final String file;
  String get video => 'assets/media/${file}_9x16_720.mp4';
  String get poster => 'assets/media/${file}_9x16.jpg';
}

bool get _videoCapable {
  try {
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  } catch (_) {
    return false;
  }
}

class BrandVideoBackground extends StatefulWidget {
  const BrandVideoBackground({super.key, required this.film, this.veil = 0.55, this.child});
  final BrandFilm film;

  /// Voile noir (0 à 1) pour que le texte reste lisible.
  final double veil;
  final Widget? child;
  @override
  State<BrandVideoBackground> createState() => _BrandVideoBackgroundState();
}

class _BrandVideoBackgroundState extends State<BrandVideoBackground> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!_videoCapable || stillMotion(context)) return;
    final c = VideoPlayerController.asset(widget.film.video, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _c = c;
    c.initialize().then((_) async {
      await c.setVolume(0);
      await c.setLooping(true);
      await c.play();
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(widget.film.poster, fit: BoxFit.cover, gaplessPlayback: true),
        if (c != null)
          AnimatedOpacity(
            opacity: _ready ? 1 : 0,
            duration: const Duration(milliseconds: 600),
            child: _ready
                ? FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
                  )
                : const SizedBox.shrink(),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: widget.veil * 0.6),
                Colors.black.withValues(alpha: widget.veil),
                Colors.black.withValues(alpha: (widget.veil + 0.3).clamp(0, 1)),
              ],
            ),
          ),
        ),
        ?widget.child,
      ],
    );
  }
}
