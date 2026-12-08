// Lancer une commande vocale : écoute (Android), sinon champ de texte ; puis ouverture de la page
// comprise selon le profil de la personne connectée (core/voice.dart).
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/voice.dart';
import '../strings.dart';
import 'common.dart';

const _tabs = {'/fil', '/boutique', '/directs', '/panier', '/moi'};

/// Écoute, comprend et ouvre. [listen] remplaçable dans les essais.
Future<void> runVoiceCommand(
  BuildContext context, {
  Future<String?> Function({required bool fr})? listen,
}) async {
  final s = S.of(context);
  final scope = AppScope.of(context);
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final fr = s.lang != 'en';
  String? role;
  if (scope.auth.signedIn) {
    try {
      role = (await scope.api.me()).role;
    } catch (_) {}
  }
  if (!context.mounted) return;
  var heard = await (listen ?? listenOnce)(fr: fr);
  if (!context.mounted) return;
  // Pas de reconnaissance vocale sur cet appareil (ordinateur, essai) : on tape la phrase.
  heard ??= await _typed(context);
  if (heard == null || heard.trim().isEmpty) return;
  final intent = understandVoice(heard, role: role);
  if (intent == null) {
    messenger?.showSnackBar(
      SnackBar(content: Text(s.t('voiceNotUnderstood', {'text': heard}))),
    );
    return;
  }
  if (intent.isSearch) {
    router.go(Uri(path: '/boutique', queryParameters: {'q': intent.query}).toString());
  } else if (_tabs.contains(intent.route)) {
    router.go(intent.route);
  } else {
    router.push(intent.route);
  }
}

Future<String?> _typed(BuildContext context) {
  final s = S.of(context);
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.t('voiceTitle')),
      content: TextField(
        key: const Key('voice-typed'),
        controller: ctl,
        autofocus: true,
        decoration: InputDecoration(hintText: s.t('voiceHint')),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('voice-go'),
          onPressed: () => Navigator.pop(c, ctl.text),
          child: Text(s.t('voiceGo')),
        ),
      ],
    ),
  );
}

/// Bouton micro des barres de titre.
class VoiceButton extends StatelessWidget {
  const VoiceButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('voice-button'),
    tooltip: S.of(context).t('voiceTitle'),
    icon: const Icon(Icons.mic),
    onPressed: () => runVoiceCommand(context),
  );
}
