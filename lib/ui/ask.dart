// Saisie courte en feuille basse : les barres d'actions et formulaires larges du site deviennent
// une feuille à portée de pouce.
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import 'common.dart';

enum AskKind { text, lines, number, choice, date, dateTime, flag }

class AskField {
  const AskField(
    this.key,
    this.label, {
    this.kind = AskKind.text,
    this.required = true,
    this.initial,
    this.min = 0,
    this.max = 500,
    this.options = const [],
    this.help,
  });
  final String key;
  final String label;
  final AskKind kind;
  final bool required;
  final Object? initial;

  /// Longueur pour un texte, valeur pour un nombre.
  final int min;
  final int max;

  /// (valeur, libellé) pour `choice`.
  final List<(String, String)> options;
  final String? help;
}

/// Renvoie les valeurs saisies, ou null si la personne ferme la feuille.
Future<Map<String, dynamic>?> askSheet(
  BuildContext context, {
  required String title,
  String? intro,
  List<AskField> fields = const [],
  String? confirm,
  bool danger = false,
}) => showModalBottomSheet<Map<String, dynamic>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _AskSheet(title: title, intro: intro, fields: fields, confirm: confirm, danger: danger),
);

class _AskSheet extends StatefulWidget {
  const _AskSheet({required this.title, this.intro, required this.fields, this.confirm, required this.danger});
  final String title;
  final String? intro;
  final List<AskField> fields;
  final String? confirm;
  final bool danger;
  @override
  State<_AskSheet> createState() => _AskSheetState();
}

class _AskSheetState extends State<_AskSheet> {
  final _form = GlobalKey<FormState>();
  final _text = <String, TextEditingController>{};
  final _other = <String, Object?>{};

  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      switch (f.kind) {
        case AskKind.text || AskKind.lines || AskKind.number:
          _text[f.key] = TextEditingController(text: f.initial == null ? '' : '${f.initial}');
        case AskKind.flag:
          _other[f.key] = f.initial == true;
        case AskKind.choice:
          final known = f.options.any((o) => o.$1 == f.initial);
          _other[f.key] = known ? f.initial : null;
        case AskKind.date || AskKind.dateTime:
          _other[f.key] = f.initial;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final out = <String, dynamic>{};
    for (final f in widget.fields) {
      final Object? v = switch (f.kind) {
        AskKind.text || AskKind.lines => _text[f.key]!.text.trim(),
        AskKind.number => int.tryParse(_text[f.key]!.text.trim()),
        AskKind.date => (_other[f.key] as DateTime?)?.toIso8601String().substring(0, 10),
        AskKind.dateTime => (_other[f.key] as DateTime?)?.toUtc().toIso8601String(),
        _ => _other[f.key],
      };
      if (v != null && v != '') out[f.key] = v;
    }
    Navigator.of(context).pop(out);
  }

  Future<void> _pickDate(AskField f, FormFieldState<Object?> st) async {
    final now = DateTime.now();
    final cur = _other[f.key] as DateTime? ?? now;
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(now.year - 5), lastDate: DateTime(now.year + 5));
    if (d == null || !mounted) return;
    var v = d;
    if (f.kind == AskKind.dateTime) {
      final h = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
      if (h == null || !mounted) return;
      v = DateTime(d.year, d.month, d.day, h.hour, h.minute);
    }
    setState(() => _other[f.key] = v);
    st.didChange(v);
  }

  Widget _field(AskField f) {
    final s = S.of(context);
    final deco = InputDecoration(labelText: f.label, helperText: f.help, helperMaxLines: 4, border: const OutlineInputBorder());
    return switch (f.kind) {
      AskKind.text || AskKind.lines => TextFormField(
        key: Key('ask-${f.key}'),
        controller: _text[f.key],
        decoration: deco,
        maxLines: f.kind == AskKind.lines ? 4 : 1,
        maxLength: f.max,
        validator: (v) {
          final n = (v ?? '').trim().length;
          if (n == 0) return f.required ? s.t('rs_required') : null;
          return n < f.min ? s.t('rs_tooShort', {'n': '${f.min}'}) : null;
        },
      ),
      AskKind.number => TextFormField(
        key: Key('ask-${f.key}'),
        controller: _text[f.key],
        decoration: deco,
        keyboardType: TextInputType.number,
        validator: (v) {
          final x = (v ?? '').trim();
          if (x.isEmpty) return f.required ? s.t('rs_required') : null;
          final n = int.tryParse(x);
          return n == null || n < f.min || n > f.max ? s.t('rs_range', {'a': '${f.min}', 'b': '${f.max}'}) : null;
        },
      ),
      AskKind.choice => DropdownButtonFormField<String>(
        key: Key('ask-${f.key}'),
        initialValue: _other[f.key] as String?,
        isExpanded: true,
        decoration: deco,
        items: [for (final (v, l) in f.options) DropdownMenuItem(value: v, child: Text(l, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => _other[f.key] = v,
        validator: (v) => v == null && f.required ? s.t('rs_required') : null,
      ),
      AskKind.flag => SwitchListTile(
        key: Key('ask-${f.key}'),
        contentPadding: EdgeInsets.zero,
        title: Text(f.label),
        subtitle: f.help == null ? null : Text(f.help!),
        value: _other[f.key] == true,
        onChanged: (v) => setState(() => _other[f.key] = v),
      ),
      AskKind.date || AskKind.dateTime => FormField<Object?>(
        initialValue: _other[f.key],
        validator: (v) => v == null && f.required ? s.t('rs_required') : null,
        builder: (st) => ListTile(
          key: Key('ask-${f.key}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(f.label),
          subtitle: Text(
            st.errorText ?? (_other[f.key] == null ? s.t('rs_chooseDate') : dateTime(context, _other[f.key]! as DateTime, time: f.kind == AskKind.dateTime)),
          ),
          onTap: () => _pickDate(f, st),
        ),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(widget.title, style: Theme.of(context).textTheme.titleLarge)),
              if (widget.intro != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(widget.intro!)),
              const SizedBox(height: 16),
              for (final f in widget.fields) Padding(padding: const EdgeInsets.only(bottom: 12), child: _field(f)),
              FilledButton(
                key: const Key('ask-ok'),
                style: widget.danger ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
                onPressed: _submit,
                child: Text(widget.confirm ?? s.t('save')),
              ),
              const SizedBox(height: 4),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s.t('cancel'))),
            ],
          ),
        ),
      ),
    );
  }
}
