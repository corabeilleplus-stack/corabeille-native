// Appeler un numéro selon l'appareil (lib/core/capabilities.dart) : le téléphone compose le
// numéro ; un appareil sans ligne téléphonique (ordinateur, tablette, télévision) montre le
// numéro à recopier ou à copier, au lieu d'un bouton qui n'ouvrirait rien.
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../strings.dart';
import 'capabilities.dart';

Future<void> callNumber(BuildContext context, String number) async {
  final n = number.trim();
  if (n.isEmpty) return;
  if (DeviceCaps.of(context).phoneCalls) {
    try {
      await launchUrl(Uri(scheme: 'tel', path: n));
    } catch (_) {}
    return;
  }
  final s = S.of(context);
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      key: const Key('call-number'),
      title: Text(s.t('callFromPhone')),
      content: SelectableText(n, style: Theme.of(c).textTheme.headlineSmall),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: n));
            if (c.mounted) Navigator.pop(c);
          },
          child: Text(s.t('ta_copy')),
        ),
        FilledButton(onPressed: () => Navigator.pop(c), child: Text(s.t('close'))),
      ],
    ),
  );
}
