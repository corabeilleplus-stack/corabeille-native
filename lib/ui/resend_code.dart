// « Renvoyer le code » (propriétaire, 08/12/2026 : code non reçu sur WhatsApp, aucun moyen d'en
// redemander un). Compte à rebours de 60 s (le service de connexion refuse un nouveau code plus
// tôt), puis bouton de renvoi ; rappel que le code arrive par WhatsApp sur ce numéro.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../strings.dart';

class ResendCode extends StatefulWidget {
  const ResendCode({
    super.key,
    required this.onResend,
    this.wait = const Duration(seconds: 60),
  });

  /// Redemande un code ; true si le serveur l'a envoyé (l'écran affiche lui-même l'erreur).
  final Future<bool> Function() onResend;
  final Duration wait;

  @override
  State<ResendCode> createState() => _ResendCodeState();
}

class _ResendCodeState extends State<ResendCode> {
  Timer? _timer;
  late int _left;
  bool _busy = false;
  bool _resent = false;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    _left = widget.wait.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = _left > 0 ? _left - 1 : 0);
      if (_left == 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      final ok = await widget.onResend();
      if (ok && mounted) {
        setState(() => _resent = true);
        _restart();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _resent ? s.t('codeResent') : s.t('codeHelpWhatsapp'),
          style: t.bodySmall,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('resend-code'),
            icon: const Icon(Icons.refresh),
            onPressed: _busy || _left > 0 ? null : _go,
            label: Text(
              _left > 0
                  ? s.t('resendIn', {'s': '$_left'})
                  : s.t('resendCode'),
            ),
          ),
        ),
      ],
    );
  }
}
