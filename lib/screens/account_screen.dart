// Mon compte (propriétaire, 09/12/2026 : « les paramètres et options de profil comme sur le
// site »). Mêmes fonctions et mêmes règles que le centre de compte du site (AccountCenter,
// src/lib/account.server.ts) : un code à usage unique protège chaque changement sensible
// (mot de passe, numéro : code sur l'ancien ET le nouveau, e-mail, ville et quartier, nom revu
// par l'administration, informations confidentielles déjà données), une alerte part après
// chaque changement, tout est inscrit dans l'historique. L'application ne décide de rien.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../api.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/resend_code.dart';

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// Demande un code (accountSendCode) et le fait saisir. Avec [verify], le code est vérifié
/// (accountVerifyCode) et le ticket rendu ; sinon le code saisi est rendu tel quel (le serveur
/// le vérifie lui-même : nouveau numéro, nouvelle adresse).
Future<String?> askCode(
  BuildContext context, {
  required String purpose,
  String? target,
  String? intro,
  bool verify = true,
}) async {
  final api = AppScope.of(context).api;
  final s = S.of(context);
  Map<String, dynamic> sent;
  try {
    sent = _map(await api.fn('accountSendCode', {
      'purpose': purpose,
      'target': ?target,
    }));
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
    return null;
  }
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CodeDialog(
      api: api,
      purpose: purpose,
      target: target,
      verify: verify,
      intro: intro ??
          s.t('acc_codeSentTo', {
            'to': '${sent['to'] ?? ''}',
            'via': sent['channel'] == 'email' ? s.t('acc_viaEmail') : s.t('acc_viaWhatsapp'),
          }),
    ),
  );
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({
    required this.api,
    required this.purpose,
    required this.target,
    required this.verify,
    required this.intro,
  });
  final Api api;
  final String purpose;
  final String? target;
  final bool verify;
  final String intro;
  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _ok() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = S.of(context).t('acc_code6'));
      return;
    }
    if (!widget.verify) {
      Navigator.pop(context, code);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = _map(await widget.api.fn('accountVerifyCode', {'purpose': widget.purpose, 'code': code}));
      if (mounted) Navigator.pop(context, '${r['ticket']}');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('code')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.intro),
          TextField(
            key: const Key('acc-code'),
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _ok(),
          ),
          ResendCode(
            onResend: () async {
              try {
                await widget.api.fn('accountSendCode', {
                  'purpose': widget.purpose,
                  'target': ?widget.target,
                });
                return true;
              } catch (e) {
                if (mounted) setState(() => _error = errorText(context, e));
                return false;
              }
            },
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('acc-code-ok'),
          onPressed: _busy ? null : _ok,
          child: Text(s.t('confirm')),
        ),
      ],
    );
  }
}

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Map<String, dynamic>? _a;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Api get _api => AppScope.of(context).api;

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final a = _map(await _api.fn('accountGet'));
      if (mounted) setState(() => _a = a);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _do(Future<dynamic> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      _say(done);
      await _load();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  /// Formulaire en feuille : champs, puis valeurs saisies (ou null si annulé).
  Future<Map<String, String>?> _form(
    String title,
    List<(String, String, String, TextInputType)> fields, {
    String? note,
  }) =>
      showModalBottomSheet<Map<String, String>>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _FormSheet(title: title, fields: fields, note: note),
      );

  Future<void> _changeName() async {
    final s = S.of(context);
    final full = '${_a?['full_name'] ?? ''}'.trim();
    final v = await _form(s.t('acc_name'), [
      ('last_name', s.t('lastName'), '', TextInputType.name),
      ('first_names', s.t('firstNames'), '', TextInputType.name),
    ], note: full.isEmpty ? null : s.t('acc_nameNote'));
    if (v == null || !mounted) return;
    String? ticket;
    if (full.isNotEmpty) {
      ticket = await askCode(context, purpose: 'name');
      if (ticket == null) return;
    }
    if (!mounted) return;
    await _do(
      () => _api.fn('accountName', {
        'last_name': v['last_name'],
        'first_names': v['first_names'],
        'ticket': ?ticket,
      }),
      full.isEmpty ? s.t('acc_saved') : s.t('acc_nameSent'),
    );
  }

  Future<void> _changePhone() async {
    final s = S.of(context);
    final v = await _form(s.t('acc_phone'), [
      ('phone', s.t('acc_newPhone'), '+229', TextInputType.phone),
    ], note: _a?['phone_verified'] == true ? s.t('acc_phoneNote') : null);
    if (v == null || !mounted) return;
    final phone = (v['phone'] ?? '').replaceAll(RegExp(r'[^\d+]'), '');
    String? old;
    if (_a?['phone_verified'] == true) {
      old = await askCode(context, purpose: 'phone_old', intro: s.t('acc_oldPhoneCode'));
      if (old == null || !mounted) return;
    }
    final code = await askCode(context, purpose: 'phone_new', target: phone, verify: false);
    if (code == null || !mounted) return;
    await _do(
      () => _api.fn('accountPhoneConfirm', {'code': code, 'ticket_old': ?old}),
      s.t('acc_phoneDone'),
    );
  }

  Future<void> _changeEmail() async {
    final s = S.of(context);
    final v = await _form(s.t('acc_email'), [
      ('email', s.t('acc_newEmail'), '', TextInputType.emailAddress),
    ]);
    if (v == null || !mounted) return;
    String? old;
    if (_a?['phone_verified'] == true) {
      old = await askCode(context, purpose: 'phone_old', intro: s.t('acc_oldPhoneCode'));
      if (old == null || !mounted) return;
    }
    final code = await askCode(context, purpose: 'email_new', target: v['email'], verify: false);
    if (code == null || !mounted) return;
    await _do(
      () => _api.fn('accountEmailConfirm', {'code': code, 'ticket_old': ?old}),
      s.t('acc_emailDone'),
    );
  }

  Future<void> _changePlace() async {
    final s = S.of(context);
    final v = await _form(s.t('acc_place'), [
      ('city', s.t('city'), '${_a?['city'] ?? ''}', TextInputType.text),
      ('district', s.t('district'), '${_a?['district'] ?? ''}', TextInputType.text),
    ]);
    if (v == null || !mounted) return;
    final first = '${_a?['city'] ?? ''}'.isEmpty || '${_a?['district'] ?? ''}'.isEmpty;
    final same = v['city'] == '${_a?['city']}' && v['district'] == '${_a?['district']}';
    if (same) return;
    String? ticket;
    if (!first) {
      ticket = await askCode(context, purpose: 'address');
      if (ticket == null || !mounted) return;
    }
    await _do(
      () => _api.fn('accountPlace', {'city': v['city'], 'district': v['district'], 'ticket': ?ticket}),
      s.t('acc_saved'),
    );
  }

  Future<void> _changePassword() async {
    final s = S.of(context);
    final useCode = await showDialog<bool>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text(s.t('acc_password')),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, false),
            child: Text(s.t('acc_withCurrent')),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, true),
            child: Text(s.t('acc_withCode')),
          ),
        ],
      ),
    );
    if (useCode == null || !mounted) return;
    String? ticket;
    if (useCode) {
      ticket = await askCode(context, purpose: 'password');
      if (ticket == null || !mounted) return;
    }
    final v = await _form(s.t('acc_password'), [
      if (!useCode) ('current', s.t('acc_currentPassword'), '', TextInputType.visiblePassword),
      ('password', s.t('acc_newPassword'), '', TextInputType.visiblePassword),
    ], note: s.t('acc_passwordRule'));
    if (v == null || !mounted) return;
    await _do(
      () => _api.fn('accountPassword', {
        'password': v['password'],
        if (!useCode) 'current_password': v['current'],
        'ticket': ?ticket,
      }),
      s.t('acc_passwordDone'),
    );
  }

  static const _privateFields = [
    ('birth_date', 'acc_birth', TextInputType.datetime),
    ('profession', 'acc_profession', TextInputType.text),
    ('address_detail', 'acc_address', TextInputType.streetAddress),
    ('landmark', 'acc_landmark', TextInputType.text),
    ('emergency_name', 'acc_emergencyName', TextInputType.name),
    ('emergency_phone', 'acc_emergencyPhone', TextInputType.phone),
    ('backup_email', 'acc_backupEmail', TextInputType.emailAddress),
  ];

  Future<void> _changePrivate() async {
    final s = S.of(context);
    final cur = _map(_a?['private']);
    final v = await _form(
      s.t('acc_private'),
      [for (final f in _privateFields) (f.$1, s.t(f.$2), '${cur[f.$1] ?? ''}', f.$3)],
      note: s.t('acc_privateNote'),
    );
    if (v == null || !mounted) return;
    final changes = <String, dynamic>{};
    var replacing = false;
    for (final f in _privateFields) {
      final now = v[f.$1] ?? '';
      final was = '${cur[f.$1] ?? ''}';
      if (now == was) continue;
      changes[f.$1] = now.isEmpty ? null : now;
      if (was.isNotEmpty) replacing = true;
    }
    if (changes.isEmpty) return;
    if (replacing) {
      final ticket = await askCode(context, purpose: 'private');
      if (ticket == null || !mounted) return;
      changes['ticket'] = ticket;
    }
    await _do(() => _api.fn('accountPrivate', changes), s.t('acc_saved'));
  }

  Future<void> _history() async {
    final s = S.of(context);
    List<Map<String, dynamic>> items = const [];
    try {
      final r = _map(await _api.fn('accountHistory'));
      items = [for (final x in (r['items'] as List? ?? const [])) _map(x)];
    } catch (e) {
      if (mounted) _say(errorText(context, e));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.t('acc_history'), style: Theme.of(sheet).textTheme.titleMedium),
            if (items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(s.t('acc_historyEmpty'))),
            for (final it in items)
              ListTile(
                dense: true,
                title: Text(s.has('acc_k_${it['kind']}') ? s.t('acc_k_${it['kind']}') : '${it['kind']}'),
                subtitle: Text(dateTime(context, DateTime.tryParse('${it['created_at'] ?? ''}'))),
              ),
          ],
        ),
      ),
    );
  }

  /// Mes données (APDP) : même export que le site, enregistré en fichier puis partagé
  /// (enregistrer, envoyer par e-mail…).
  Future<void> _export() async {
    final s = S.of(context);
    try {
      final data = await _api.fn('memberDataExport');
      final f = File('${Directory.systemTemp.path}/corabeille-mes-donnees.json');
      await f.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      await SharePlus.instance.share(
        ShareParams(files: [XFile(f.path, mimeType: 'application/json')], subject: s.t('acc_export')),
      );
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  Future<void> _delete() async {
    final s = S.of(context);
    Map<String, dynamic> st;
    try {
      st = _map(await _api.fn('memberDeletionState'));
    } catch (e) {
      if (mounted) _say(errorText(context, e));
      return;
    }
    if (!mounted) return;
    if (st['enabled'] != true || st['can_request'] != true) {
      _say(st['can_request'] == false ? s.t('acc_deleteTeam') : s.t('acc_deleteClosed'));
      return;
    }
    final v = await _form(s.t('acc_delete'), [
      ('email', s.t('acc_deleteEmail'), '', TextInputType.emailAddress),
      ('reason', s.t('acc_deleteReason'), '', TextInputType.text),
    ], note: s.t('acc_deleteNote'));
    if (v == null || !mounted) return;
    try {
      await _api.fn('memberDeletionRequest', {
        'email': v['email'],
        if ((v['reason'] ?? '').isNotEmpty) 'reason': v['reason'],
      });
      if (!mounted) return;
      _say(s.t('acc_deleteDone'));
      await AppScope.of(context).auth.signOut();
    } catch (e) {
      if (mounted) _say(errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(appBar: AppBar(title: Text(s.t('acc_title'))), body: _body(context));
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final a = _a;
    if (a == null) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final pendingName = _map(a['pending_name']);
    final priv = _map(a['private']);
    Widget row(String key, IconData icon, String title, String value, VoidCallback onTap, {String? extra}) =>
        ListTile(
          key: Key(key),
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text([value, ?extra].where((x) => x.isNotEmpty).join('\n')),
          trailing: const Icon(Icons.edit_outlined),
          onTap: onTap,
        );
    final filledPrivate = _privateFields.where((f) => '${priv[f.$1] ?? ''}'.isNotEmpty).length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(s.t('acc_intro'), style: t.bodySmall),
          ),
          row('acc-row-name', Icons.badge_outlined, s.t('acc_name'), '${a['full_name'] ?? '—'}', _changeName,
              extra: pendingName.isEmpty ? null : s.t('acc_namePending', {'name': '${pendingName['new_name']}'})),
          row(
            'acc-row-phone',
            Icons.phone_android,
            s.t('acc_phone'),
            '${a['phone'] ?? '—'}',
            _changePhone,
            extra: a['phone'] == null ? null : (a['phone_verified'] == true ? s.t('acc_verified') : s.t('acc_notVerified')),
          ),
          row('acc-row-email', Icons.alternate_email, s.t('acc_email'), '${a['email'] ?? '—'}', _changeEmail),
          row(
            'acc-row-place',
            Icons.place_outlined,
            s.t('acc_place'),
            [a['district'], a['city']].where((x) => x != null && '$x'.isNotEmpty).join(', '),
            _changePlace,
          ),
          row('acc-row-password', Icons.lock_outline, s.t('acc_password'), '••••••••', _changePassword),
          row(
            'acc-row-private',
            Icons.shield_outlined,
            s.t('acc_private'),
            s.t('acc_privateCount', {'n': '$filledPrivate', 'total': '${_privateFields.length}'}),
            _changePrivate,
            extra: priv['id_last4'] != null ? s.t('acc_idOnFile', {'last4': '${priv['id_last4']}'}) : null,
          ),
          ListTile(
            key: const Key('acc-row-history'),
            leading: const Icon(Icons.history),
            title: Text(s.t('acc_history')),
            trailing: const Icon(Icons.chevron_right),
            onTap: _history,
          ),
          ListTile(
            key: const Key('acc-row-export'),
            leading: const Icon(Icons.download_outlined),
            title: Text(s.t('acc_export')),
            subtitle: Text(s.t('acc_exportHint')),
            onTap: _export,
          ),
          ListTile(
            key: const Key('acc-row-delete'),
            leading: Icon(Icons.person_remove_outlined, color: Theme.of(context).colorScheme.error),
            title: Text(s.t('acc_delete')),
            onTap: _delete,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(s.t('acc_alertNote'), style: t.bodySmall?.copyWith(color: goldText(context))),
          ),
        ],
      ),
    );
  }
}

class _FormSheet extends StatefulWidget {
  const _FormSheet({required this.title, required this.fields, this.note});
  final String title;
  final List<(String, String, String, TextInputType)> fields;
  final String? note;
  @override
  State<_FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<_FormSheet> {
  late final Map<String, TextEditingController> _ctrls = {
    for (final f in widget.fields) f.$1: TextEditingController(text: f.$3),
  };

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
            if (widget.note != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.note!)),
            for (final f in widget.fields)
              TextField(
                key: Key('acc-${f.$1}'),
                controller: _ctrls[f.$1],
                keyboardType: f.$4,
                obscureText: f.$4 == TextInputType.visiblePassword,
                decoration: InputDecoration(labelText: f.$2),
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('acc-form-ok'),
              onPressed: () => Navigator.pop(context, {
                for (final e in _ctrls.entries) e.key: e.value.text.trim(),
              }),
              child: Text(s.t('continue')),
            ),
          ],
        ),
      ),
    );
  }
}
