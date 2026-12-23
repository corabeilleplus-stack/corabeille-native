// Bulle abeille flottante (propriétaire, 08/12/2026) : déplaçable partout sur l'écran, elle se
// range contre le bord le plus proche. Un appui ouvre l'accès rapide : Urgence abeilles en
// premier, puis boutique, panier, directs et espace personnel.
import 'voice_command.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/display.dart';
import '../strings.dart';
import '../theme.dart';
import 'bee.dart';
import 'season.dart' show SeasonHatOn;

class BeeBubble extends StatefulWidget {
  const BeeBubble({super.key, required this.child, this.bottomInset = 0});
  final Widget child;

  /// Hauteur à laisser libre en bas (barre d'onglets).
  final double bottomInset;
  @override
  State<BeeBubble> createState() => _BeeBubbleState();
}

class _BeeBubbleState extends State<BeeBubble> {
  static Offset? _saved; // garde la place pendant l'ouverture de l'application
  static bool _hidden = false;
  Offset? _pos;
  bool _dragging = false;
  static const _size = 60.0;

  Offset _clamp(Offset p, Size area, EdgeInsets pad) => Offset(
    p.dx.clamp(8, area.width - _size - 8),
    p.dy.clamp(pad.top + 8, area.height - _size - widget.bottomInset - 8),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final area = Size(box.maxWidth, box.maxHeight);
        final pad = MediaQuery.paddingOf(context);
        _pos ??=
            _saved ??
            Offset(
              area.width - _size - 12,
              area.height - _size - widget.bottomInset - 24,
            );
        final pos = _clamp(_pos!, area, pad);
        return Stack(
          children: [
            widget.child,
            if (!_hidden && (DisplayScope.maybeOf(context)?.bubble ?? true))
              AnimatedPositioned(
                duration: _dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                left: pos.dx,
                top: pos.dy,
                child: Semantics(
                  button: true,
                  label: s.t('bubbleLabel'),
                  child: GestureDetector(
                    key: const Key('bee-bubble'),
                    onPanStart: (_) => setState(() => _dragging = true),
                    onPanUpdate: (d) => setState(() => _pos = pos + d.delta),
                    onPanEnd: (_) => setState(() {
                      _dragging = false;
                      // Se range contre le bord le plus proche.
                      final left = pos.dx + _size / 2 < area.width / 2;
                      _pos = Offset(
                        left ? 12 : area.width - _size - 12,
                        pos.dy,
                      );
                      _saved = _pos;
                    }),
                    onTap: () => _menu(context),
                    child: SeasonHatOn(
                      size: _size,
                      child: Material(
                        elevation: 8,
                        shape: const CircleBorder(
                          side: BorderSide(color: Brand.gold, width: 2.5),
                        ),
                        color: Brand.black,
                        clipBehavior: Clip.antiAlias,
                        child: const LiveBee(size: _size),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _menu(BuildContext context) {
    final s = S.of(context);
    final router = GoRouter.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) {
        Widget tile(IconData i, String label, VoidCallback go) => ListTile(
          leading: Icon(i),
          title: Text(label),
          onTap: () {
            Navigator.of(c).pop();
            go();
          },
        );
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            FilledButton.icon(
              key: const Key('bubble-emergency'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB3261E),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () {
                Navigator.of(c).pop();
                router.push('/urgence');
              },
              icon: const BeeMark(size: 26),
              label: Text(s.t('beeEmergency')),
            ),
            const SizedBox(height: 8),
            tile(Icons.mic, s.t('voiceTitle'), () => runVoiceCommand(this.context)),
            tile(
              Icons.search,
              s.t('bubbleSearch'),
              () => router.go('/boutique'),
            ),
            tile(
              Icons.shopping_cart_outlined,
              s.t('cart'),
              () => router.go('/panier'),
            ),
            tile(
              Icons.sensors_outlined,
              s.t('lives'),
              () => router.go('/directs'),
            ),
            tile(Icons.person_outline, s.t('me'), () => router.go('/moi')),
            tile(Icons.visibility_off_outlined, s.t('bubbleHide'), () {
              setState(() => _hidden = true);
            }),
          ],
        );
      },
    );
  }
}
