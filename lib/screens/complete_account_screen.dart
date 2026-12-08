// Compte obligatoire (comme CompleteAccountGate du site) : nom, téléphone vérifié, ville et
// quartier, une étape à la fois, par les MÊMES fonctions du serveur (pont) :
// accountName, accountSendCode + accountPhoneConfirm, accountPlace.
import 'package:material_ui/material_ui.dart';

import '../ui/resend_code.dart';
import '../models.dart';
import '../strings.dart';
import '../ui/common.dart';

class CompleteAccount extends StatefulWidget {
  const CompleteAccount({super.key, required this.me, required this.onDone});
  final Me me;
  final VoidCallback onDone;
  @override
  State<CompleteAccount> createState() => _CompleteAccountState();
}

class _CompleteAccountState extends State<CompleteAccount> {
  final _last = TextEditingController();
  final _first = TextEditingController();
  final _phone = TextEditingController(text: '+229');
  final _code = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _city.text = widget.me.city ?? '';
    _district.text = widget.me.district ?? '';
  }

  @override
  void dispose() {
    for (final c in [_last, _first, _phone, _code, _city, _district]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {bool done = true}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (done) widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final missing = widget.me.missing;
    final t = Theme.of(context).textTheme;
    final List<Widget> step;
    if (missing.contains('name')) {
      step = [
        TextField(
          controller: _last,
          decoration: InputDecoration(labelText: s.t('lastName')),
        ),
        TextField(
          controller: _first,
          decoration: InputDecoration(labelText: s.t('firstNames')),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(
                  () => api.fn('accountName', {
                    'last_name': _last.text.trim(),
                    'first_names': _first.text.trim(),
                  }),
                ),
          child: Text(s.t('save')),
        ),
      ];
    } else if (missing.contains('phone')) {
      final phone = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
      step = [
        Text(s.t('stepPhone'), style: t.titleMedium),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: s.t('phone')),
          onChanged: (_) => setState(() {}),
        ),
        if (_codeSent) ...[
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: InputDecoration(
              labelText: s.t('code'),
              helperText: s.t('codeSent'),
            ),
          ),
          ResendCode(
            onResend: () async {
              await _run(
                () => api.fn('accountSendCode', {
                  'purpose': 'phone_new',
                  'target': phone,
                }),
                done: false,
              );
              return _error == null;
            },
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : () => setState(() => _codeSent = false),
              child: Text(s.t('changeNumber')),
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy || phone.length < 9
              ? null
              : () => _codeSent
                    ? _run(
                        () => api.fn('accountPhoneConfirm', {
                          'code': _code.text.trim(),
                        }),
                      )
                    : _run(() async {
                        await api.fn('accountSendCode', {
                          'purpose': 'phone_new',
                          'target': phone,
                        });
                        if (mounted) setState(() => _codeSent = true);
                      }, done: false),
          child: Text(_codeSent ? s.t('confirm') : s.t('sendCode')),
        ),
      ];
    } else {
      step = [
        Text(s.t('stepPlace'), style: t.titleMedium),
        TextField(
          controller: _city,
          decoration: InputDecoration(labelText: s.t('city')),
        ),
        TextField(
          controller: _district,
          decoration: InputDecoration(labelText: s.t('district')),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(
                  () => api.fn('accountPlace', {
                    'city': _city.text.trim(),
                    'district': _district.text.trim(),
                  }),
                ),
          child: Text(s.t('save')),
        ),
      ];
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(s.t('completeTitle'), style: t.headlineSmall),
        const SizedBox(height: 4),
        Text(s.t('completeIntro')),
        const SizedBox(height: 16),
        ...step,
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
