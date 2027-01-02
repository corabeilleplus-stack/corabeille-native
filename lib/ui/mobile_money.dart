// Paiement Mobile Money réutilisable (14/12/2026) : même circuit que la caisse
// (checkout_screen.dart) et que PawapayPayment du site, pour tout ce qui donne un « contexte de
// paiement » (billet d'événement, échéance…) :
//   1. pawapayStart (partnerId = contexte donné par le serveur, numéro du payeur) ;
//   2. pawapayStatus toutes les 4 s, 4 min au plus ;
//   3. confirmation par la fonction propre à l'objet payé (le serveur revérifie chez pawaPay ;
//      lui seul déclare payé). Une référence obtenue n'est jamais suivie d'un nouveau « Payer ».
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../strings.dart';
import 'common.dart';
import 'pay_method.dart';
import '../theme.dart';

const _startErrors = {
  'phone_invalid': 'e_phoneInvalid',
  'phone_unsupported': 'e_phoneUnsupported',
  'too_many': 'e_tooMany',
  'already_paid': 'e_alreadyPaid',
  'context_unknown': 'e_contextUnknown',
  'country_unavailable': 'e_countryUnavailable',
};
const _failures = {
  'INSUFFICIENT_BALANCE': 'f_insufficient',
  'PAYMENT_NOT_APPROVED': 'f_notApproved',
  'PAYER_NOT_FOUND': 'f_payerNotFound',
  'PAYER_LIMIT_REACHED': 'f_limit',
};

/// Feuille de paiement ; renvoie true quand la confirmation du serveur a réussi.
Future<bool?> payWithMobileMoney(
  BuildContext context, {
  required int amount,
  required String partnerId,
  required String description,
  required Future<void> Function(String depositId) confirm,
}) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      builder: (_) => _MobileMoneySheet(amount: amount, partnerId: partnerId, description: description, confirm: confirm),
    );

class _MobileMoneySheet extends StatefulWidget {
  const _MobileMoneySheet({required this.amount, required this.partnerId, required this.description, required this.confirm});
  final int amount;
  final String partnerId;
  final String description;
  final Future<void> Function(String depositId) confirm;
  @override
  State<_MobileMoneySheet> createState() => _MobileMoneySheetState();
}

class _MobileMoneySheetState extends State<_MobileMoneySheet> {
  static const _every = Duration(seconds: 4);
  static const _max = Duration(minutes: 4);
  final _choice = PayChoice();
  bool _loading = true;
  String? _deposit;
  DateTime? _started;
  Timer? _timer;
  String? _error;
  bool _busy = false;
  bool _sandbox = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_choice.loaded && _loading) {
      _choice.load(AppScope.of(context).api).whenComplete(() {
        if (mounted) setState(() => _loading = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _choice.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      try {
        final info = await api.fn('pawapayInfo');
        _sandbox = info is Map && info['mode'] == 'sandbox';
      } catch (_) {}
      final r = await api.fn('pawapayStart', await _choice.startBody(widget.partnerId));
      _deposit = '${(r as Map)['depositId']}';
      unawaited(_choice.afterStart(r['provider'] as String?));
      _started = DateTime.now();
      _timer = Timer(_every, _tick);
    } on ApiError catch (e) {
      final m = e.message ?? '';
      setState(() => _error = m.startsWith('rejected:')
          ? s.t(_failures[m.substring(9)] ?? 'f_other')
          : s.t(_startErrors[m] ?? 'e_unavailable'));
    } catch (_) {
      setState(() => _error = s.t('e_unavailable'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _tick() async {
    if (!mounted || _deposit == null) return;
    final s = S.of(context);
    var state = 'pending';
    String? code;
    try {
      final r = await AppScope.of(context).api.fn('pawapayStatus', {'depositId': _deposit});
      state = '${(r as Map)['state']}';
      code = r['failure'] as String?;
    } catch (_) {}
    if (!mounted) return;
    if (state == 'completed') {
      if (_sandbox) return setState(() => (_deposit = null, _error = s.t('mm_sandbox')));
      try {
        await widget.confirm(_deposit!);
        if (mounted) setState(() => _done = true);
      } catch (e) {
        if (mounted) setState(() => _error = errorText(context, e));
      }
      return;
    }
    if (state == 'failed') {
      return setState(() => (_deposit = null, _error = s.t(_failures[code] ?? 'f_other')));
    }
    if (DateTime.now().difference(_started!) > _max) {
      return setState(() => _error = s.t('mm_timeout'));
    }
    _timer = Timer(_every, _tick);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final waiting = _deposit != null && !_done && _error == null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.description, style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('mm_amount', {'x': fcfa(context, widget.amount)}), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          if (_done) ...[
            Icon(Icons.check_circle, color: Status.success(context), size: 48),
            Text(s.t('mm_done'), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(key: const Key('mm-close'), onPressed: () => Navigator.pop(context, true), child: Text(s.t('close'))),
          ] else if (waiting) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(s.t('mm_waiting')),
          ] else ...[
            if (_deposit == null) ...[
              if (_loading)
                const LinearProgressIndicator()
              else
                PayMethodFields(choice: _choice, onChanged: () => setState(() {})),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('mm-pay'),
                onPressed: _busy || _loading || !_choice.ready ? null : _start,
                child: Text(s.t('mm_pay', {'x': fcfa(context, widget.amount)})),
              ),
            ],
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.t('close'))),
          ],
        ],
      ),
    );
  }
}
