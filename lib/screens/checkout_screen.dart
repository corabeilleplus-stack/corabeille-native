// Caisse et paiement Mobile Money : EXACTEMENT le circuit de la caisse du site
// (src/views/Checkout.jsx et src/components/payment/PawapayPayment.jsx), par le pont :
//   1. securePayment « prepare » : le serveur crée la commande, réserve le stock et calcule
//      le montant (jamais l'application) ;
//   2. pawapayStart : demande envoyée sur le téléphone de la personne ;
//   3. pawapayStatus toutes les 4 s (4 min au plus) ; attente INDÉTERMINÉE seulement ;
//   4. securePayment « confirm » : le serveur revérifie chez pawaPay ; lui seul déclare payé.
// Une référence obtenue n'est jamais suivie d'un nouveau « Payer » (risque de double débit).
import '../core/json.dart';
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/pay_method.dart';
import 'checkout_summary.dart';

const _pollEvery = Duration(seconds: 4);
const _maxWait = Duration(minutes: 4);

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

enum _Step {
  form,
  pay,
  waiting,
  confirming,
  success,
  failed,
  unverified,
  sandboxDone,
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, this.subscriptionId});

  /// Échéance d'un abonnement du membre (« Payer l'échéance ») : la remise est déduite par le serveur.
  final String? subscriptionId;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  Future<(Map<String, dynamic>, Me)>? _setup;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  final _choice = PayChoice();
  String? _mode;
  String? _zone;
  // Parité avec la caisse du site (27/12/2026) : adresses enregistrées et bons du membre.
  List<Map<String, dynamic>> _addresses = const [];
  List<Map<String, dynamic>> _vouchers = const [];
  String? _voucher;
  Position? _point;
  String _balanceMode = 'online';
  bool _busy = false;
  String? _error;
  _Step _step = _Step.form;
  Map<String, dynamic>?
  _payment; // réponse de « prepare » : id, amount, partnerId…
  Map<String, dynamic>? _payInfo; // pawapayInfo : enabled, mode
  String? _depositId;
  String _operator = 'MTN MoMo';
  String? _failure;
  String? _done; // texte de succès
  Timer? _timer;
  DateTime? _startedAt;

  Api get _api => AppScope.of(context).api;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setup ??= _load();
  }

  Future<(Map<String, dynamic>, Me)> _load() async {
    final settings = Map<String, dynamic>.from(
      await _api.fn('publicSalesSettings') as Map,
    );
    final me = await _api.me();
    _name.text = me.fullName ?? '';
    _email.text = me.email ?? '';
    _phone.text = me.phone ?? '';
    _choice.phone.text = (me.phone ?? '').replaceFirst(RegExp(r'^\+229'), '');
    final modes = _modes(settings);
    _mode = modes.length == 1 ? modes.first : null;
    // Membre seulement (le serveur refuse les autres profils) : jamais bloquant.
    try {
      _addresses = jsonList(jsonMap(await _api.fn('memberAddresses', {}))['addresses']);
      final def = _addresses.where((a) => a['is_default'] == true).firstOrNull;
      if (def != null && _address.text.isEmpty) _address.text = _addressText(def);
    } catch (_) {}
    try {
      final v = jsonMap(await _api.fn('memberVouchers', {}));
      if (v['enabled'] == true) _vouchers = jsonList(v['vouchers']);
    } catch (_) {}
    return (settings, me);
  }

  String _addressText(Map<String, dynamic> a) => [a['recipient_name'], a['district'], a['city'], a['landmark'], a['details'], a['recipient_phone']]
      .where((x) => '${x ?? ''}'.trim().isNotEmpty)
      .join(', ');

  List<String> _modes(Map<String, dynamic> s) => [
    if (s['delivery_own_team'] == true || s['delivery_carrier'] == true)
      'delivery',
    if (s['delivery_pickup'] == true) 'pickup',
  ];

  @override
  void dispose() {
    _timer?.cancel();
    _choice.dispose();
    for (final c in [_name, _email, _phone, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _locate() async {
    final s = S.of(context);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        setState(() => _error = s.t('positionDenied'));
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (mounted) setState(() => _point = p);
    } catch (_) {
      if (mounted) setState(() => _error = s.t('positionDenied'));
    }
  }

  String _msg(Object e) => errorText(context, e);

  Future<void> _prepare(Map<String, dynamic> settings) async {
    final s = S.of(context);
    final cart = AppScope.of(context).cart;
    final needsZone =
        _mode == 'delivery' &&
        settings['delivery_fee_mode'] == 'zone' &&
        settings['dispatch_enabled'] != true;
    final byDistance =
        _mode == 'delivery' && settings['dispatch_enabled'] == true;
    final noDelivery = _modes(settings).isEmpty;
    if (_name.text.trim().isEmpty ||
        _email.text.trim().isEmpty ||
        _phone.text.trim().isEmpty ||
        (!noDelivery && _mode == null) ||
        (_mode == 'delivery' && _address.text.trim().isEmpty) ||
        (needsZone && _zone == null) ||
        (byDistance && _point == null)) {
      setState(() => _error = s.t('fillRequired'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _api.fn('securePayment', {
        'action': 'prepare',
        'kind': 'order',
        'customer': {
          'customer_name': _name.text.trim(),
          'customer_email': _email.text.trim(),
          'customer_phone': _phone.text.trim(),
          'shipping_address': _mode == 'delivery' ? _address.text.trim() : '',
          'notes': _notes.text.trim(),
        },
        'delivery': {
          'mode': noDelivery ? null : _mode,
          'zone_id': needsZone ? _zone : null,
          if (byDistance && _point != null) 'lat': _point!.latitude,
          if (byDistance && _point != null) 'lng': _point!.longitude,
          'balance_mode': _balanceMode,
        },
        'items': [
          for (final l in cart.lines)
            {'product_id': l.item.id, 'quantity': l.quantity},
        ],
        if (widget.subscriptionId != null) 'subscription_id': widget.subscriptionId,
        if (_voucher != null) 'voucher_code': _voucher,
      });
      Map<String, dynamic>? info;
      try {
        info = Map<String, dynamic>.from(await _api.fn('pawapayInfo') as Map);
      } catch (_) {
        info = {'enabled': false};
      }
      if (info['enabled'] == true) await _choice.load(_api);
      if (!mounted) return;
      setState(() {
        _payment = Map<String, dynamic>.from(data as Map);
        _payInfo = info;
        _step = _Step.pay;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _msg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startPay() async {
    final s = S.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(
        await _api.fn('pawapayStart', await _choice.startBody('${_payment!['partnerId']}'))
            as Map,
      );
      _depositId = '${r['depositId']}';
      _operator = _choice.operatorName(r['provider'] as String?);
      unawaited(_choice.afterStart(r['provider'] as String?));
      _startedAt = DateTime.now();
      setState(() => _step = _Step.waiting);
      _timer = Timer(_pollEvery, _tick);
    } on ApiError catch (e) {
      final m = e.message ?? '';
      if (m.startsWith('rejected:')) {
        setState(() {
          _failure = m.substring(9);
          _step = _Step.failed;
        });
      } else {
        setState(() => _error = s.t(_startErrors[m] ?? 'e_unavailable'));
      }
    } catch (_) {
      setState(() => _error = s.t('e_unavailable'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _tick() async {
    if (!mounted || _step != _Step.waiting) return;
    var state = 'pending';
    String? code;
    try {
      final r = Map<String, dynamic>.from(
        await _api.fn('pawapayStatus', {'depositId': _depositId}) as Map,
      );
      state = '${r['state']}';
      code = r['failure'] as String?;
    } catch (_) {
      state = 'pending';
    }
    if (!mounted) return;
    if (state == 'completed') {
      if (_payInfo?['mode'] == 'sandbox') {
        setState(() => _step = _Step.sandboxDone);
        return;
      }
      setState(() => _step = _Step.confirming);
      try {
        final d = Map<String, dynamic>.from(
          await _api.fn('securePayment', {
                'action': 'confirm',
                'kind': 'order',
                'id': _payment!['id'],
                'transaction_id': _depositId,
              })
              as Map,
        );
        if (!mounted) return;
        AppScope.of(context).cart.clear();
        setState(() {
          _done = S.of(context).t('paySuccessText', {
            'n': '${d['order_number'] ?? _payment!['order_number'] ?? ''}',
            'amount': fcfa(
              context,
              (d['total'] as num?)?.round() ??
                  (_payment!['amount'] as num?)?.round(),
            ),
          });
          _step = _Step.success;
        });
      } catch (e) {
        if (mounted) {
          setState(() {
            _error = _msg(e);
            _step = _Step.unverified;
          });
        }
      }
      return;
    }
    if (state == 'failed') {
      setState(() {
        _failure = code;
        _step = _Step.failed;
      });
      return;
    }
    if (DateTime.now().difference(_startedAt!) > _maxWait) {
      setState(() {
        _error = S.of(context).t('tooLong');
        _step = _Step.unverified;
      });
      return;
    }
    _timer = Timer(_pollEvery, _tick);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scope = AppScope.of(context);
    Widget body;
    if (!scope.auth.signedIn) {
      body = EmptyState(s.t('loginToOrder'), icon: Icons.lock_outline);
    } else if (scope.cart.lines.isEmpty && _step == _Step.form) {
      body = EmptyState(s.t('cartEmpty'), icon: Icons.shopping_cart_outlined);
    } else {
      body = FutureBuilder<(Map<String, dynamic>, Me)>(
        future: _setup,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorState(
              snap.error!,
              onRetry: () => setState(() {
                _setup = _load();
              }),
            );
          }
          final (settings, me) = snap.data!;
          if (me.complete == false) {
            return EmptyState(
              s.t('completeToOrder'),
              icon: Icons.badge_outlined,
            );
          }
          return switch (_step) {
            _Step.form => _form(settings),
            _Step.pay => _pay(),
            _ => _status(),
          };
        },
      );
    }
    return PopScope(
      // Pendant l'attente de l'opérateur, on ne quitte pas l'écran par erreur.
      canPop: _step != _Step.waiting && _step != _Step.confirming,
      child: Scaffold(
        appBar: AppBar(title: Text(s.t('checkoutTitle'))),
        body: body,
      ),
    );
  }

  Widget _errorLine() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        );

  Widget _form(Map<String, dynamic> settings) {
    final s = S.of(context);
    final cart = AppScope.of(context).cart;
    final modes = _modes(settings);
    final zones = [
      for (final z in (settings['zones'] as List? ?? const []))
        if (z is Map) Map<String, dynamic>.from(z),
    ];
    final byDistance = settings['dispatch_enabled'] == true;
    final items = [for (final l in cart.lines) {'product_id': l.item.id, 'quantity': l.quantity}];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final l in cart.lines)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${l.quantity} × ${l.item.title}'),
            trailing: Text(fcfa(context, l.totalXof)),
          ),
        const Divider(),
        if (items.isNotEmpty)
          CheckoutSummary(items: items, balanceMode: _balanceMode, onBalanceMode: (v) => setState(() => _balanceMode = v)),
        TextField(
          controller: _name,
          decoration: InputDecoration(labelText: s.t('fullName')),
        ),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(labelText: s.t('emailRequired')),
        ),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: s.t('phone')),
        ),
        if (modes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            s.t('deliveryMode'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          RadioGroup<String>(
            groupValue: _mode,
            onChanged: (v) => setState(() => _mode = v),
            child: Column(
              children: [
                if (modes.contains('delivery'))
                  RadioListTile<String>(
                    value: 'delivery',
                    title: Text(s.t('modeDelivery')),
                  ),
                if (modes.contains('pickup'))
                  RadioListTile<String>(
                    value: 'pickup',
                    title: Text(s.t('modePickup')),
                    subtitle: settings['pickup_address'] is String
                        ? Text(
                            s.t('pickupAt', {
                              'address': settings['pickup_address'] as String,
                            }),
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ],
        if (_mode == 'delivery') ...[
          if (_addresses.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                for (final a in _addresses)
                  ActionChip(
                    key: Key('co-addr-${a['id']}'),
                    avatar: const Icon(Icons.location_on_outlined, size: 18),
                    label: Text('${a['label']}'),
                    onPressed: () => setState(() => _address.text = _addressText(a)),
                  ),
              ]),
            ),
          TextField(
            controller: _address,
            maxLines: 2,
            decoration: InputDecoration(labelText: s.t('address')),
          ),
          if (byDistance) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _locate,
              icon: Icon(
                _point == null ? Icons.my_location : Icons.check_circle,
                color: Brand.gold,
              ),
              label: Text(
                _point == null ? s.t('myPosition') : s.t('positionOk'),
              ),
            ),
            if (_point case final p?) DeliveryQuote(items: items, lat: p.latitude, lng: p.longitude),
          ] else if (settings['delivery_fee_mode'] == 'zone' &&
              zones.isNotEmpty) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _zone,
              decoration: InputDecoration(labelText: s.t('zone')),
              items: [
                for (final z in zones)
                  DropdownMenuItem(
                    value: '${z['id']}',
                    child: Text(
                      '${z['name']} — ${fcfa(context, (z['fee_xof'] as num?)?.round())}',
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _zone = v),
            ),
          ] else if (settings['delivery_fee_mode'] == 'manual')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(s.t('feeOnQuote')),
            ),
        ],
        TextField(
          controller: _notes,
          decoration: InputDecoration(labelText: s.t('notes')),
        ),
        if (_vouchers.isNotEmpty) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            key: const Key('co-voucher'),
            isExpanded: true,
            initialValue: _voucher,
            decoration: InputDecoration(labelText: s.t('co_voucher')),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(s.t('co_noVoucher'))),
              for (final v in _vouchers)
                DropdownMenuItem<String?>(value: '${v['code']}', child: Text('${v['code']} — ${fcfa(context, asInt(v['remaining_xof']))}')),
            ],
            onChanged: (v) => setState(() => _voucher = v),
          ),
        ],
        if (widget.subscriptionId != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('co_subscription'), key: const Key('co-sub'))),
        const SizedBox(height: 12),
        Text(s.t('cartNote'), style: Theme.of(context).textTheme.bodySmall),
        _errorLine(),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : () => _prepare(settings),
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(s.t('continuePay')),
        ),
      ],
    );
  }

  Widget _amountBox() {
    final s = S.of(context);
    final amount = (_payment?['amount'] as num?)?.round();
    final until = DateTime.tryParse('${_payment?['reserved_until'] ?? ''}');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(s.t('amountDue')),
            Text(
              fcfa(context, amount),
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(color: goldText(context)),
            ),
            if (until != null)
              Text(
                s.t('reservedUntil', {
                  'time': dateTime(context, until).split(' ').last,
                }),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  Widget _pay() {
    final s = S.of(context);
    final enabled = _payInfo?['enabled'] == true;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _amountBox(),
        const SizedBox(height: 16),
        if (!enabled) ...[
          const Icon(Icons.schedule, size: 40),
          Text(
            s.t('paySoonTitle'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(s.t('paySoonText'), textAlign: TextAlign.center),
        ] else ...[
          if (_payInfo?['mode'] == 'sandbox')
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.t('sandboxNote')),
              ),
            ),
          PayMethodFields(
            choice: _choice,
            onChanged: () => setState(() {}),
            phoneLabel: s.t('momoNumber'),
            phoneHelp: s.t('momoHelp'),
          ),
          _errorLine(),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed:
                _busy || !_choice.ready
                ? null
                : _startPay,
            icon: const Icon(Icons.smartphone),
            label: Text(
              '${s.t('pay')} ${fcfa(context, (_payment?['amount'] as num?)?.round())}',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.t('secureNote'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _status() {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final (IconData icon, String title, String text) = switch (_step) {
      _Step.waiting => (
        Icons.smartphone,
        s.t('approveOnPhone', {'operator': _operator}),
        s.t('approveHelp'),
      ),
      _Step.confirming => (
        Icons.verified_user_outlined,
        s.t('payUnverified'),
        '',
      ),
      _Step.success => (Icons.check_circle, s.t('paySuccess'), _done ?? ''),
      _Step.sandboxDone => (Icons.science_outlined, s.t('sandboxDone'), ''),
      _Step.failed => (
        Icons.error_outline,
        s.t('payFailed'),
        s.t(_failures[_failure] ?? 'f_other'),
      ),
      _ => (
        Icons.hourglass_bottom,
        s.t('payUnverified'),
        '${_error ?? ''}\n\n${s.t('payUnverifiedHelp')}',
      ),
    };
    final waiting = _step == _Step.waiting || _step == _Step.confirming;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _amountBox(),
        const SizedBox(height: 24),
        // Attente indéterminée seulement : jamais de minuteur qui « valide » un paiement.
        if (waiting)
          const Center(child: CircularProgressIndicator())
        else
          Icon(icon, size: 56, color: Brand.gold),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: t.titleLarge),
        if (text.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(text.trim(), textAlign: TextAlign.center),
        ],
        if (_step == _Step.unverified && _depositId != null) ...[
          const SizedBox(height: 8),
          SelectableText(
            _depositId!,
            textAlign: TextAlign.center,
            style: t.titleSmall,
          ),
        ],
        const SizedBox(height: 24),
        if (_step == _Step.failed)
          FilledButton(
            onPressed: () => setState(() {
              _step = _Step.pay;
              _failure = null;
              _depositId = null;
            }),
            child: Text(s.t('tryAgain')),
          ),
        if (_step == _Step.success ||
            _step == _Step.unverified ||
            _step == _Step.sandboxDone)
          FilledButton(
            onPressed: () {
              context.pop();
              context.push('/commandes');
            },
            child: Text(s.t('myOrders')),
          ),
      ],
    );
  }
}
