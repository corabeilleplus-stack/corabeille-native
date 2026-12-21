// Espace livreur : demander son argent (0201, propriétaire 21/12/2026). Même règle que le site : le
// solde vient du serveur ; un administrateur valide ou refuse avec une raison ; validé, le versement
// part sur le Mobile Money du profil livreur. Retirable tant que la demande n'est pas validée.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

const _open = {'requested', 'pending', 'failed'};

class PayoutRequestCard extends StatefulWidget {
  const PayoutRequestCard({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<PayoutRequestCard> createState() => _PayoutRequestCardState();
}

class _PayoutRequestCardState extends State<PayoutRequestCard> {
  Future<dynamic>? _future;
  final _amount = TextEditingController();
  bool _busy = false;

  Future<dynamic> _load() => AppScope.of(context).api.fn('courierWallet');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _act(String fn, Map<String, dynamic> body, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      await api.fn(fn, body);
      messenger.showSnackBar(SnackBar(content: Text(done)));
      _amount.clear();
      setState(() {
        _future = _load();
      });
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return FutureBuilder<dynamic>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done || snap.hasError) return const SizedBox.shrink();
        final w = jsonMap(snap.data);
        final payouts = jsonList(w['payouts']);
        Map<String, dynamic>? open;
        for (final p in payouts) {
          if (_open.contains(p['status'])) {
            open = p;
            break;
          }
        }
        final balance = asIntOrNull(w['balance_xof']) ?? 0;
        final typed = _amount.text.isEmpty ? balance : (int.tryParse(_amount.text) ?? 0);
        final valid = typed > 0 && typed <= balance;
        final children = <Widget>[
          Text(s.t('cw_title'), style: t.titleMedium?.copyWith(color: goldText(context))),
          const SizedBox(height: 8),
        ];
        if (open != null) {
          final o = open;
          children.addAll([
            Text('${s.t('cw_status_${o['status']}')} : ${fcfa(context, asIntOrNull(o['amount_xof']))}'),
            Text(
              dateTime(context, DateTime.tryParse('${o['requested_at'] ?? o['created_at'] ?? ''}')),
              style: t.bodySmall,
            ),
            if (o['status'] == 'requested' && o['self_requested'] == true)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  key: const Key('cw-withdraw'),
                  onPressed: _busy ? null : () => _act('courierPayoutWithdraw', {'id': '${o['id']}'}, s.t('cw_withdrawn')),
                  child: Text(s.t('cw_withdraw')),
                ),
              ),
          ]);
        } else if (w['active'] != true) {
          children.add(Text(s.t('cw_notActive')));
        } else if (balance <= 0) {
          children.add(Text(s.t('cw_nothing')));
        } else {
          children.addAll([
            TextField(
              key: const Key('cw-amount'),
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.t('cw_amount'),
                hintText: '$balance',
                helperText: s.t('cw_help', {'tail': '${w['phone_tail'] ?? '—'}'}),
                helperMaxLines: 3,
                errorText: _amount.text.isNotEmpty && !valid ? s.t('cw_amountInvalid') : null,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('cw-ask'),
              onPressed: !valid || _busy
                  ? null
                  : () => _act(
                        'courierPayoutRequest',
                        {'amount_xof': _amount.text.isEmpty ? null : typed},
                        s.t('cw_requested'),
                      ),
              child: Text(s.t('cw_ask', {'amount': fcfa(context, valid ? typed : balance)})),
            ),
          ]);
        }
        for (final p in payouts.take(10)) {
          children.add(ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('cw_status_${p['status']}')),
            subtitle: Text([
              dateTime(
                context,
                DateTime.tryParse('${p['sent_at'] ?? p['reviewed_at'] ?? p['requested_at'] ?? p['created_at'] ?? ''}'),
              ),
              if (p['reject_reason'] != null) s.t('cw_reason', {'reason': '${p['reject_reason']}'}),
            ].join('\n')),
            trailing: Text(fcfa(context, asIntOrNull(p['amount_xof']))),
          ));
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        );
      },
    );
  }
}
