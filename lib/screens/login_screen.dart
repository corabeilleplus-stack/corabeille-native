// Connexion et création de compte avec le même compte que le site : par téléphone (code
// WhatsApp ou SMS envoyé par le serveur), par e-mail et mot de passe, ou avec Google.
// Création : nom et prénoms demandés, comme sur le site ; le reste du compte (téléphone vérifié,
// ville, quartier) se complète ensuite dans « Moi ».
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'team_login.dart';
import 'tv_login.dart';
import '../core/device.dart';
import '../core/capabilities.dart';
import '../ui/resend_code.dart';
import '../core/auth.dart';
import '../strings.dart';
import '../ui/legal.dart';
import '../ui/common.dart';
import '../ui/season.dart' show SeasonLogo;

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
  final _lastName = TextEditingController();
  final _firstNames = TextEditingController();
  bool _signup = false;
  bool _codeSent = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  Future<void> _run(Future<void> Function() action) async {
    final messages = AppScope.of(context).messages;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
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
    for (final c in [
      _phone,
      _code,
      _email,
      _password,
      _lastName,
      _firstNames,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Création : nom, prénoms et case des règles cochée (jamais d'avance).
  bool get _namesOk =>
      _lastName.text.trim().isNotEmpty && _firstNames.text.trim().isNotEmpty && _legalOk;
  bool _legalOk = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final auth = AppScope.of(context).auth;
    final theme = Theme.of(context);
    final phone = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    final names = [
      TextField(
        controller: _lastName,
        textCapitalization: TextCapitalization.characters,
        autofillHints: const [AutofillHints.familyName],
        decoration: InputDecoration(labelText: s.t('lastName')),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _firstNames,
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.givenName],
        decoration: InputDecoration(labelText: s.t('firstNames')),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      LegalConsentBox(
        documents: const ['general', 'member'],
        value: _legalOk,
        onChanged: (v) => setState(() => _legalOk = v),
      ),
      const SizedBox(height: 8),
    ];

    final byPhone = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        if (_signup && !_codeSent) ...names,
        TextField(
          key: const Key('login-phone'),
          controller: _phone,
          enabled: !_codeSent,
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
            key: const Key('login-code'),
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            decoration: InputDecoration(
              labelText: s.t('code'),
              helperText: s.t('codeSent'),
            ),
          ),
          ResendCode(
            onResend: () async {
              await _run(
                () => auth.sendPhoneCode(
                  phone,
                  signup: _signup,
                  lastName: _lastName.text,
                  firstNames: _firstNames.text,
                ),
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
          key: const Key('login-phone-go'),
          onPressed: _busy || phone.length < 9 || (_signup && !_namesOk)
              ? null
              : () => _run(() async {
                  if (!_codeSent) {
                    await auth.sendPhoneCode(
                      phone,
                      signup: _signup,
                      lastName: _lastName.text,
                      firstNames: _firstNames.text,
                    );
                    if (mounted) setState(() => _codeSent = true);
                  } else {
                    await auth.verifyPhoneCode(phone, _code.text);
                  }
                }),
          child: Text(_codeSent ? s.t('confirm') : s.t('sendCode')),
        ),
      ],
    );

    final byEmail = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        if (_signup) ...names,
        TextField(
          key: const Key('login-email'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(labelText: s.t('email')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('login-password'),
          controller: _password,
          obscureText: !_showPassword,
          autofillHints: [
            _signup ? AutofillHints.newPassword : AutofillHints.password,
          ],
          decoration: InputDecoration(
            labelText: s.t('password'),
            helperText: _signup ? s.t('passwordRule') : null,
            suffixIcon: IconButton(
              tooltip: s.t(_showPassword ? 'hidePassword' : 'showPassword'),
              icon: Icon(
                _showPassword ? Icons.visibility_off : Icons.visibility,
              ),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('login-email-go'),
          onPressed:
              _busy ||
                  !_email.text.contains('@') ||
                  _password.text.length < (_signup ? 8 : 6) ||
                  (_signup && !_namesOk)
              ? null
              : () => _run(() async {
                  if (_signup) {
                    final inNow = await auth.signUpWithEmail(
                      _email.text,
                      _password.text,
                      _lastName.text,
                      _firstNames.text,
                    );
                    if (!inNow && mounted) {
                      setState(() => _info = s.t('confirmEmailSent'));
                    }
                  } else {
                    await auth.signInWithPassword(_email.text, _password.text);
                  }
                }),
          child: Text(_signup ? s.t('createAccount') : s.t('signIn')),
        ),
        if (!_signup)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy || !_email.text.contains('@')
                  ? null
                  : () => _run(() async {
                      await auth.resetPassword(_email.text);
                      if (mounted) {
                        setState(() => _info = s.t('resetSent'));
                      }
                    }),
              child: Text(s.t('forgotPassword')),
            ),
          ),
      ],
    );

    return DefaultTabController(
      length: 2,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Télévision : QR + code à confirmer avec le téléphone (pas de clavier à la télécommande).
          if (DeviceCaps.of(context).form == DeviceForm.tv) ...[
            const TvLoginPanel(),
            const SizedBox(height: 24),
          ],
          // Un seul logo : ni sur grand écran (barre latérale), ni à côté du QR de la télévision.
          if (!railShowsLogo(context) && DeviceCaps.of(context).form != DeviceForm.tv)
            Center(
              child: SeasonLogo(size: 88),
            ),
          const SizedBox(height: 12),
          Text(
            s.t(_signup ? 'createAccount' : 'login'),
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            s.t(_signup ? 'signupIntro' : 'loginIntro'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(s.t('haveAccount'))),
              ButtonSegment(value: true, label: Text(s.t('newAccount'))),
            ],
            selected: {_signup},
            onSelectionChanged: (v) => setState(() {
              _signup = v.first;
              _codeSent = false;
              _error = null;
              _info = null;
            }),
          ),
          if (auth.googleAvailable) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('login-google'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _busy ? null : () => _run(auth.signInWithGoogle),
              icon: const Icon(Icons.g_mobiledata, size: 28),
              label: Text(s.t('continueGoogle')),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(s.t('or')),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
            ),
          ] else
            const SizedBox(height: 12),
          TabBar(
            tabs: [
              Tab(text: s.t('byPhone')),
              Tab(text: s.t('byEmail')),
            ],
          ),
          // Hauteur adaptée au contenu (les champs du nom s'ajoutent à la création).
          _TabBody(children: [byPhone, byEmail]),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_info != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_info!, style: theme.textTheme.bodyMedium),
            ),
          const SizedBox(height: 24),
          const Divider(),
          // Administration et gestion : comptes sans e-mail ni mot de passe (empreinte + code).
          OutlinedButton.icon(
            key: const Key('login-team'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _busy ? null : () => showTeamLogin(context),
            icon: const Icon(Icons.admin_panel_settings),
            label: Text(s.t('teamLogin')),
          ),
          const SizedBox(height: 8),
          // Pages publiques du site, sans compte (parité du 28/12/2026).
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                key: const Key('login-services'),
                onPressed: () => context.push('/services'),
                child: Text(s.t('pp_services')),
              ),
              TextButton(
                key: const Key('login-opportunities'),
                onPressed: () => context.push('/opportunites'),
                child: Text(s.t('pp_opportunities')),
              ),
              TextButton(
                key: const Key('login-contact'),
                onPressed: () => context.push('/contact'),
                child: Text(s.t('pp_contact')),
              ),
              TextButton(
                onPressed: () => context.push('/a-propos'),
                child: Text(s.t('about')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Contenu de l'onglet ouvert, à sa hauteur naturelle (pas de hauteur fixe qui coupe).
class _TabBody extends StatefulWidget {
  const _TabBody({required this.children});
  final List<Widget> children;
  @override
  State<_TabBody> createState() => _TabBodyState();
}

class _TabBodyState extends State<_TabBody> {
  TabController? _tabs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabs?.removeListener(_changed);
    _tabs = DefaultTabController.of(context)..addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _tabs?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.children[_tabs?.index ?? 0];
}
