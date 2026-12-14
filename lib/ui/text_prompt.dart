// Demande d'un texte dans une boîte de dialogue. Le champ appartient à la boîte (il est libéré
// avec elle, après l'animation de fermeture : jamais « utilisé après libération »).
import 'package:material_ui/material_ui.dart';

import '../strings.dart';

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? label,
  String? helper,
  String? okLabel,
  bool obscure = false,
  bool multiline = false,
  TextInputType? keyboard,
  String keyPrefix = 'prompt',
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PromptDialog(
        title: title,
        initial: initial,
        label: label,
        helper: helper,
        okLabel: okLabel,
        obscure: obscure,
        multiline: multiline,
        keyboard: keyboard,
        keyPrefix: keyPrefix,
      ),
    );

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.initial,
    this.label,
    this.helper,
    this.okLabel,
    required this.obscure,
    required this.multiline,
    this.keyboard,
    required this.keyPrefix,
  });
  final String title;
  final String initial;
  final String? label;
  final String? helper;
  final String? okLabel;
  final bool obscure;
  final bool multiline;
  final TextInputType? keyboard;
  final String keyPrefix;
  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: Key('${widget.keyPrefix}-field'),
        controller: _c,
        autofocus: true,
        obscureText: widget.obscure,
        minLines: widget.multiline ? 3 : 1,
        maxLines: widget.multiline ? 8 : 1,
        keyboardType: widget.keyboard,
        decoration: InputDecoration(labelText: widget.label, helperText: widget.helper, helperMaxLines: 3),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: Key('${widget.keyPrefix}-ok'),
          onPressed: () => Navigator.pop(context, _c.text.trim()),
          child: Text(widget.okLabel ?? s.t('save')),
        ),
      ],
    );
  }
}
