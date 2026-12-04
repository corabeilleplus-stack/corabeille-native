// Messages du serveur (toujours en français) traduits à l'affichage, avec la MÊME table que le
// site (GET /api/app/v1/messages/en) : texte exact, gabarits {a}, {b}…, morceaux « a · b ».
class ServerMessages {
  ServerMessages([Map<String, String> table = const {}]) {
    use(table);
  }

  Map<String, String> _table = const {};
  List<(RegExp, String, List<String>)> _patterns = const [];

  void use(Map<String, String> table) {
    _table = table;
    _patterns = [
      for (final e in table.entries)
        if (RegExp(r'\{\w+\}').hasMatch(e.key)) _compile(e.key, e.value),
    ];
  }

  static (RegExp, String, List<String>) _compile(String fr, String en) {
    final names = <String>[];
    final src = fr.splitMapJoin(
      RegExp(r'\{(\w+)\}'),
      onMatch: (m) {
        names.add(m[1]!);
        return '(.+?)';
      },
      onNonMatch: RegExp.escape,
    );
    return (RegExp('^$src\$', dotAll: true), en, names);
  }

  String? _pattern(String msg) {
    for (final (re, en, names) in _patterns) {
      final m = re.firstMatch(msg);
      if (m == null) continue;
      var out = en;
      for (var i = 0; i < names.length; i++) {
        final v = m[i + 1]!;
        out = out.replaceAll('{${names[i]}}', _table[v] ?? v);
      }
      return out;
    }
    return null;
  }

  /// Traduit si la table est chargée ; un message inconnu reste tel quel (jamais vide).
  String tr(String msg) {
    if (_table.isEmpty || msg.isEmpty) return msg;
    final known = _table[msg];
    if (known != null) return known;
    final fields = RegExp(
      r'^Certains champs ne sont pas acceptés : (.+)\.$',
    ).firstMatch(msg);
    if (fields != null) return 'Some fields are not accepted: ${fields[1]}.';
    final p = _pattern(msg);
    if (p != null) return p;
    if (msg.contains(' · ')) {
      final parts = msg.split(' · ');
      final out = [for (final x in parts) _table[x] ?? _pattern(x) ?? x];
      return out.join(' · ');
    }
    return msg;
  }
}
