// Boîte « motif » commune (décisions de l'administration, refus, contre-passation…), qui gère
// elle-même ses champs (pas de champ libéré pendant l'animation de fermeture).
import 'package:material_ui/material_ui.dart';

import '../strings.dart';

/// Motif d'une décision (obligatoire : 3 caractères au moins, sauf [optional]) ; avec
/// [emailToCopy], l'adresse doit être recopiée (fermeture d'un compte).
class ReasonDialog extends StatefulWidget {
  const ReasonDialog({
    super.key,
    required this.title,
    this.emailToCopy,
    this.optional = false,
    this.label,
    this.okLabel,
    this.keyPrefix = 'ta',
  });
  final String title;
  final String? emailToCopy;
  final bool optional;

  /// Libellé du champ et du bouton (par défaut : « Motif » et « Confirmer »).
  final String? label;
  final String? okLabel;

  /// Préfixe des clés du champ et du bouton (essais) : « préfixe-reason », « préfixe-reason-ok ».
  final String keyPrefix;
  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<ReasonDialog> {
  final _reason = TextEditingController();
  final _email = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final email = widget.emailToCopy;
    final ok = (widget.optional || _reason.text.trim().length >= 3) &&
        (email == null || _email.text.trim().toLowerCase() == email.toLowerCase());
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: Key('${widget.keyPrefix}-reason'),
            controller: _reason,
            maxLength: 500,
            onChanged: (_) => setState(() {}),
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(
              labelText: widget.label ?? s.t(widget.optional ? 'ta_reason' : 'ta_reasonNeeded'),
            ),
          ),
          if (email != null)
            TextField(
              key: const Key('ta-confirm-email'),
              controller: _email,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('ta_typeEmail', {'email': email})),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: Key('${widget.keyPrefix}-reason-ok'),
          onPressed: ok ? () => Navigator.pop(context, _reason.text.trim()) : null,
          child: Text(widget.okLabel ?? s.t('confirm')),
        ),
      ],
    );
  }
}
