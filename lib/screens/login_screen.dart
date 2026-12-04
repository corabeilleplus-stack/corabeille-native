// Connexion avec le même compte que le site : par téléphone (code WhatsApp ou SMS envoyé par le
// serveur) ou par e-mail et mot de passe.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth.dart';
import '../strings.dart';
import '../ui/common.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key});
  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _phone = TextEditingController(text: '+229');
  final _code = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    final messages = AppScope.of(context).messages;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = messages.tr(authErrorMessage(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_phone, _code, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final auth = AppScope.of(context).auth;
    final phone = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    return DefaultTabController(
      length: 2,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Image.asset('assets/brand/logo.png', width: 88, height: 88),
          ),
          const SizedBox(height: 12),
          Text(
            s.t('login'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(s.t('loginIntro'), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          TabBar(
            tabs: [
              Tab(text: s.t('byPhone')),
              Tab(text: s.t('byEmail')),
            ],
          ),
          SizedBox(
            height: 260,
            child: TabBarView(
              children: [
                Column(
                  children: [
                    const SizedBox(height: 16),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: InputDecoration(
                        labelText: s.t('phone'),
                        hintText: s.t('phoneHint'),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (_codeSent) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _code,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        maxLength: 6,
                        decoration: InputDecoration(
                          labelText: s.t('code'),
                          helperText: s.t('codeSent'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy || phone.length < 9
                          ? null
                          : () => _run(() async {
                              if (!_codeSent) {
                                await auth.sendPhoneCode(phone);
                                if (mounted) setState(() => _codeSent = true);
                              } else {
                                await auth.verifyPhoneCode(phone, _code.text);
                              }
                            }),
                      child: Text(_codeSent ? s.t('confirm') : s.t('sendCode')),
                    ),
                  ],
                ),
                Column(
                  children: [
                    const SizedBox(height: 16),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(labelText: s.t('email')),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(labelText: s.t('password')),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () => auth.signInWithPassword(
                                _email.text,
                                _password.text,
                              ),
                            ),
                      child: Text(s.t('signIn')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => context.push('/a-propos'),
            child: Text(s.t('about')),
          ),
        ],
      ),
    );
  }
}
