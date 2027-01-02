// Miellerie : l'écran de l'atelier, relié par le Wi-Fi au poste enregistré (lib/core/poste.dart).
// Trois temps : relier l'appareil avec le QR du poste, choisir son nom et taper son code, puis
// travailler. Marche sans Internet et sans compte CORABEILLE : c'est le poste qui vérifie la
// personne et son rôle. Les actions sont dans miellerie_forms.dart.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/capabilities.dart';
import '../core/haptics.dart';
import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';
import 'miellerie_forms.dart';
import 'miellerie_hygiene.dart';
import 'miellerie_label.dart';
import 'miellerie_orders.dart';
import 'miellerie_recall.dart';
import 'miellerie_scan.dart';
import 'miellerie_photos.dart';
import 'miellerie_team.dart';
import 'miellerie_vente.dart';

/// Entrée vers la miellerie, montrée seulement sur un appareil déjà relié à un poste.
class MiellerieEntry extends StatefulWidget {
  const MiellerieEntry({super.key});
  @override
  State<MiellerieEntry> createState() => _MiellerieEntryState();
}

class _MiellerieEntryState extends State<MiellerieEntry> {
  @override
  void initState() {
    super.initState();
    unawaited(poste.load());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: poste,
        builder: (context, _) => !poste.registered
            ? const SizedBox.shrink()
            : Card(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: CompactTile(
                  key: const Key('open-miellerie'),
                  icon: Icons.factory_outlined,
                  title: S.of(context).t('mi_title'),
                  subtitle: S.of(context).t('mi_entryHint'),
                  onTap: () => context.push('/miellerie'),
                ),
              ),
      );
}

class MiellerieScreen extends StatefulWidget {
  const MiellerieScreen({super.key, this.invitation});

  /// Contenu d'un QR de poste lu par le scanner de l'application.
  final String? invitation;
  @override
  State<MiellerieScreen> createState() => _MiellerieScreenState();
}

class _MiellerieScreenState extends State<MiellerieScreen> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(() async {
      await poste.load();
      if (!mounted) return;
      setState(() => _ready = true);
      final raw = widget.invitation;
      if (raw != null) {
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) await registerPoste(context, raw);
      }
    }());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: poste,
        builder: (context, _) {
          final s = S.of(context);
          final me = poste.me;
          return Scaffold(
            appBar: AppBar(
              title: Text(s.t('mi_title')),
              actions: [
                if (me != null)
                  TextButton.icon(
                    key: const Key('mi-leave'),
                    onPressed: poste.signOut,
                    icon: const Icon(Icons.logout),
                    label: Text(s.t('mi_leave')),
                  ),
              ],
            ),
            body: !_ready
                ? const Center(child: CircularProgressIndicator())
                : !poste.registered
                    ? const _Register()
                    : me == null
                        ? const _Login()
                        : Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: (_) => poste.touch(),
                            child: _Home(key: ValueKey(me['id']), me: me),
                          ),
          );
        },
      );
}

/// Relie l'appareil après l'accord de la personne : l'adresse du poste est toujours montrée.
Future<void> registerPoste(BuildContext context, String raw) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String t) => messenger.showSnackBar(SnackBar(content: Text(t)));
  final i = PosteInvitation.parse(raw);
  if (i == null) return say(s.t('mi_regBad'));
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.t('mi_regTitle')),
      content: Text([
        s.t('mi_regConfirm', {'address': i.host}),
        if (poste.registered) s.t('mi_regAgain'),
      ].join('\n\n')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('mi-reg-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('mi_regOk'))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await poste.register(i);
    say(s.t('mi_regDone'));
  } catch (e) {
    if (context.mounted) say(posteError(context, e));
  }
}

class _Register extends StatefulWidget {
  const _Register();
  @override
  State<_Register> createState() => _RegisterState();
}

class _RegisterState extends State<_Register> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.factory_outlined, size: 56, color: Brand.gold),
        const SizedBox(height: 16),
        Text(s.t('mi_regTitle'), style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Text(s.t('mi_regHelp'), textAlign: TextAlign.center),
        const SizedBox(height: 24),
        if (DeviceCaps.of(context).cameraScan)
          FilledButton.icon(
            key: const Key('mi-reg-scan'),
            icon: const Icon(Icons.qr_code_scanner),
            label: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(s.t('mi_regScan'))),
            onPressed: () async {
              final v = await scanCode(context);
              if (v != null && context.mounted) await registerPoste(context, v);
            },
          ),
        const SizedBox(height: 20),
        TextField(
          key: const Key('mi-reg-text'),
          controller: _text,
          decoration: InputDecoration(labelText: s.t('mi_regManual')),
          onSubmitted: (v) => registerPoste(context, v),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Connexion

class _Login extends StatefulWidget {
  const _Login();
  @override
  State<_Login> createState() => _LoginState();
}

class _LoginState extends State<_Login> {
  List<Map<String, dynamic>>? _people;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final p = await poste.people();
      if (mounted) {
        setState(() {
          _people = p;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _forget() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('mi_forget')),
        content: Text(s.t('mi_forgetText')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('cancel'))),
          FilledButton(key: const Key('mi-forget-ok'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('confirm'))),
        ],
      ),
    );
    if (ok == true) await poste.forget();
  }

  Future<void> _first() async {
    final saved = await showDialog<bool>(context: context, builder: (_) => const _FirstCode());
    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t('mi_codeSaved'))));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final people = _people;
    final e = _error;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (e != null) ...[
            EmptyState(
              e is PosteRefused && e.status == 401 ? s.t('mi_refusedDevice') : posteError(context, e),
              icon: Icons.wifi_off,
            ),
            Center(child: FilledButton(onPressed: _load, child: Text(s.t('retry')))),
          ] else if (people == null)
            const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
          else ...[
            Text(s.t('mi_who'), style: t.headlineSmall),
            const SizedBox(height: 12),
            if (people.isEmpty) EmptyState(s.t('mi_nobody'), icon: Icons.person_outline),
            for (final p in people)
              Card(
                child: ListTile(
                  key: Key('mi-person-${p['id']}'),
                  minTileHeight: 64,
                  leading: const Icon(Icons.person_outline, color: Brand.gold),
                  title: Text('${p['nom']}', style: t.titleMedium),
                  onTap: () => showDialog<void>(context: context, builder: (_) => _CodeDialog(person: p)),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('mi-first'),
              onPressed: _first,
              icon: const Icon(Icons.key_outlined),
              label: Text(s.t('mi_first')),
            ),
          ],
          const SizedBox(height: 24),
          TextButton(key: const Key('mi-forget'), onPressed: _forget, child: Text(s.t('mi_forget'))),
        ],
      ),
    );
  }
}

/// Envoi d'un court formulaire dans une boîte, avec son erreur affichée dessous.
mixin _DialogSend<W extends StatefulWidget> on State<W> {
  bool busy = false;
  String? error;

  Future<void> send(Future<void> Function() call) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await call();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      setState(() {
        busy = false;
        error = posteError(context, e);
      });
    }
  }

  Widget problem() => error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(error!, key: const Key('mi-dialog-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        );
}

Widget _codeField(String id, TextEditingController c, String label, {ValueChanged<String>? onSubmitted, bool focus = false}) => TextField(
      key: Key('mi-$id'),
      controller: c,
      autofocus: focus,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: TextInputType.number,
      maxLength: 6,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(labelText: label, counterText: ''),
    );

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.person});
  final Map<String, dynamic> person;
  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> with _DialogSend {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _go() {
    if (_code.text.length < 4 || busy) return;
    unawaited(send(() => poste.signIn('${widget.person['id']}', _code.text)));
    _code.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text('${widget.person['nom']}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_codeField('code', _code, s.t('mi_code'), onSubmitted: (_) => _go(), focus: true), problem()],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('mi-enter'), onPressed: busy ? null : _go, child: Text(s.t('mi_enter'))),
      ],
    );
  }
}

class _FirstCode extends StatefulWidget {
  const _FirstCode();
  @override
  State<_FirstCode> createState() => _FirstCodeState();
}

class _FirstCodeState extends State<_FirstCode> with _DialogSend {
  final _once = TextEditingController();
  final _code = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    _once.dispose();
    _code.dispose();
    _again.dispose();
    super.dispose();
  }

  void _go() {
    final s = S.of(context);
    final code = _code.text;
    final bad = _once.text.trim().isEmpty || !RegExp(r'^(\d{4}|\d{6})$').hasMatch(code)
        ? s.t('mi_fill')
        : code != _again.text
            ? s.t('mi_codesDiffer')
            : null;
    if (bad != null) return setState(() => error = bad);
    unawaited(send(() => poste.chooseCode(_once.text, code)));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('mi_first')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('mi_firstHelp')),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mi-once'),
              controller: _once,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: s.t('mi_oneTime')),
            ),
            const SizedBox(height: 12),
            _codeField('new-code', _code, s.t('mi_newCode')),
            const SizedBox(height: 12),
            _codeField('new-code2', _again, s.t('mi_newCode2')),
            problem(),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(key: const Key('mi-first-ok'), onPressed: busy ? null : _go, child: Text(s.t('save'))),
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Accueil

const _kWorkshop = {'operateur', 'responsable'};
const _kMeasure = {..._kWorkshop, 'qualite'};

Future<bool> loadWax() async {
  try {
    return (await poste.get('/v1/cire')).containsKey('temperature_max');
  } on PosteRefused catch (e) {
    if (e.status == 404) return false;
    rethrow;
  }
}

class _Home extends StatefulWidget {
  const _Home({super.key, required this.me});
  final Map<String, dynamic> me;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  List<Map<String, dynamic>>? _lots;
  /// Nettoyages prévus ; null avec un poste d'avant la version 0.5.0.
  List<Map<String, dynamic>>? _cleaning;
  List<Map<String, dynamic>> _orders = const [];

  /// Scan des pots étiquetés : arrivé dans le poste avec les ordres (0.7.0).
  bool _scans = false;
  bool _allOrders = false;

  /// Filière cire : arrivée dans le poste avec la version 0.11.0.
  bool _wax = false;

  /// Rappels de lots ; null avec un poste d'avant la version 0.12.0.
  List<Map<String, dynamic>>? _recalls;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final lots = jsonList((await poste.get('/v1/lots'))['lots']);
      final cleaning = await loadCleaning();
      final orders = await loadOrders();
      final wax = await loadWax();
      final recalls = await loadRecalls();
      if (mounted) {
        setState(() {
          _lots = lots;
          _orders = orders ?? const [];
          _scans = orders != null;
          _wax = wax;
          _recalls = recalls;
          _cleaning = cleaning;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Ouvre une fiche avec la liste des lots du moment, puis relit la liste.
  Future<void> _open(Future<Widget> Function(List<Map<String, dynamic>> lots) page) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final lots = jsonList((await poste.get('/v1/lots'))['lots']);
      final p = await page(lots);
      if (!mounted) return;
      await openPostePage<void>(context, p);
      if (mounted && poste.me != null) await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _jar({int? format}) => _open((lots) async =>
      JarringForm(lots: lots, formats: jsonList((await poste.get('/v1/formats'))['formats']), format: format));

  Future<void> _scanLot() async {
    final scanned = await scanCode(context);
    if (scanned == null || !mounted || poste.me == null) return;
    setState(() => _busy = true);
    try {
      final code = await lotByScan(scanned, _lots ?? const []);
      if (!mounted) return;
      if (code == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).t('mi_notHere'))));
        return;
      }
      await openPostePage<void>(context, LotPage(code: code));
      if (mounted && poste.me != null) await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      final r = await poste.resend();
      if (!mounted) return;
      await showPosteResult(context, r);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final role = poste.role;
    final lots = _lots;
    final blocked = _busy || poste.pending != null;
    final actions = [
      if (_kWorkshop.contains(role)) ...[
        ('receive', Icons.input, () => _open((_) async => ReceptionForm(wax: _wax))),
        ('extract', Icons.settings_outlined, () => _open((l) async => ExtractionForm(lots: l))),
        ('transfer', Icons.swap_horiz, () => _open((l) async => TransferForm(lots: l))),
      ],
      if (_kMeasure.contains(role)) ...[
        ('humidity', Icons.water_drop_outlined, () => _open((l) async => MeasureForm(lots: l, humidity: true))),
        ('temperature', Icons.thermostat, () => _open((l) async => MeasureForm(lots: l, humidity: false))),
      ],
      if (_kWorkshop.contains(role))
        ('jar', Icons.inventory_2_outlined, _jar),
      if (_kWorkshop.contains(role) && _scans)
        ('scan', Icons.qr_code_scanner, () => _open((_) async => const JarScanPage())),
      if (role != 'comptable' && _cleaning != null) ('clean', Icons.cleaning_services_outlined, () => _open((_) async => const HygienePage())),
      if (const {'responsable', 'qualite', 'administrateur'}.contains(role) && _recalls != null)
        ('recall', Icons.campaign_outlined, () => _open((_) async => const RecallsPage())),
      if (role == 'administrateur') ('products', Icons.sell_outlined, () => _open((_) async => const ProductsPage())),
      if (role == 'administrateur') ('team', Icons.manage_accounts_outlined, () => _open((_) async => const TeamPage())),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${widget.me['nom']}', style: t.headlineSmall),
          Text(s.t('mi_role_$role'), style: t.bodyMedium),
          if (widget.me['mise_a_jour'] case final String version)
            Padding(
              key: const Key('mi-update'),
              padding: const EdgeInsets.only(top: 12),
              child: Text(s.t('mi_update').replaceAll('{v}', version)),
            ),
          for (final r in (_recalls ?? const <Map<String, dynamic>>[]).where(isOpenRecall))
            RecallNotice(r, onOpen: () => _open((_) async => const RecallsPage())),
          if (_cleaning case final c? when role != 'comptable') CleaningNotice(c),
          if (poste.pending != null)
            Container(
              key: const Key('mi-pending'),
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: toneColor(context, Tone.warn), borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.t('mi_pending')),
                  const SizedBox(height: 8),
                  FilledButton(key: const Key('mi-resend'), onPressed: _busy ? null : _resend, child: Text(s.t('mi_resend'))),
                ],
              ),
            ),
          if (_orders.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(s.t('mi_orders'), style: t.titleLarge),
            for (final o in _allOrders ? _orders : _orders.take(3))
              OrderCard(
                o,
                // Sans miel contrôlé, la mise en pot n'aurait aucun lot à proposer.
                onJar: _kWorkshop.contains(role) && !blocked && o['etat'] != 'waiting' ? () => _jar(format: asInt(o['format'])) : null,
              ),
            if (!_allOrders && _orders.length > 3)
              TextButton(
                key: const Key('mi-orders-all'),
                onPressed: () => setState(() => _allOrders = true),
                child: Text(s.t('mi_ordersAll', {'n': '${_orders.length}'})),
              ),
          ],
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 840 ? 3 : box.maxWidth >= 480 ? 2 : 1;
              final width = (box.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (id, icon, open) in actions)
                    SizedBox(
                      width: width,
                      child: Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          key: Key('mi-do-$id'),
                          enabled: !blocked,
                          minTileHeight: 72,
                          leading: Icon(icon, size: 30, color: Brand.gold),
                          title: Text(s.t('mi_a_$id'), style: t.titleMedium),
                          subtitle: Text(forKind(s, 'mi_h_$id', _wax && const {'extract', 'transfer', 'jar'}.contains(id))),
                          onTap: open,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text(s.t('mi_lots'), style: t.titleLarge)),
            if (DeviceCaps.of(context).cameraScan)
              IconButton(
                key: const Key('mi-scan-lot'),
                tooltip: s.t('mi_scanLot'),
                onPressed: _busy ? null : _scanLot,
                icon: const Icon(Icons.qr_code_scanner),
              ),
          ]),
          if (_error != null)
            Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(posteError(context, _error!)))
          else if (lots == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (lots.isEmpty)
            EmptyState(s.t('mi_noLots')),
          for (final l in lots ?? const <Map<String, dynamic>>[])
            ListTile(
              key: Key('mi-lot-${l['code']}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${l['code']}', style: t.titleMedium),
              subtitle: Text('${stageText(s, l)} · ${s.t('mi_left', {'kg': kilos(context, l['reste_g'])})}'),
              trailing: LotState('${l['etat']}'),
              onTap: () async {
                await openPostePage<void>(context, LotPage(code: '${l['code']}'));
                if (mounted && poste.me != null) await _load();
              },
            ),
        ],
      ),
    );
  }
}

class LotState extends StatelessWidget {
  const LotState(this.state, {super.key});
  final String state;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: toneColor(context, switch (state) { 'libre' => Tone.ok, 'en_controle' => Tone.warn, _ => Tone.bad }),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(S.of(context).t('mi_state_$state'), style: Theme.of(context).textTheme.labelSmall),
      );
}

/// Fiche d'un lot : ses récoltes d'origine, et les décisions de la qualité.
class LotPage extends StatefulWidget {
  const LotPage({super.key, required this.code});
  final String code;
  @override
  State<LotPage> createState() => _LotPageState();
}

class _LotPageState extends State<LotPage> {
  Map<String, dynamic>? _lot;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final l = await poste.get('/v1/lots/${widget.code}');
      if (mounted) {
        setState(() {
          _lot = l;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _decide({required bool release}) async {
    final s = S.of(context);
    // La cire n'a pas de mesure d'humidité : la qualité écrit ce qu'elle a contrôlé.
    final control = release && isWax(_lot!) && _lot!['stade'] == 'vrac';
    final optional = release && !control && _lot!['etat'] != 'bloque';
    final why = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(
        title: s.t(release ? 'mi_release' : 'mi_block'),
        optional: optional,
        label: control ? s.t('mi_waxControl') : optional ? s.t('mi_releaseReason') : null,
        keyPrefix: 'mi',
      ),
    );
    if (why == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await poste.act(release ? '/v1/liberations' : '/v1/blocages', {'lot': widget.code, if (why.isNotEmpty) 'motif': why});
      if (mounted) Haptics.success(context);
      await _load();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
      // Réponse perdue : l'accueil propose le renvoi.
      if (poste.pending != null) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _out() async {
    await openPostePage<void>(context, OutForm(lot: _lot!));
    if (!mounted || poste.me == null) return;
    // Réponse perdue : l'accueil propose le renvoi.
    poste.pending == null ? await _load() : Navigator.pop(context);
  }

  Future<void> _recall() async {
    final s = S.of(context);
    final why = await showDialog<String>(
      context: context,
      builder: (_) => ReasonDialog(title: s.t('mi_recallSure'), label: s.t('mi_recallWhy'), keyPrefix: 'mi'),
    );
    if (why == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await poste.act('/v1/rappels', {'lot': widget.code, 'motif': why});
      if (!mounted) return;
      Haptics.success(context);
      await openPostePage<void>(context, const RecallsPage());
      if (mounted && poste.me != null) await _load();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posteError(context, e))));
      if (poste.pending != null) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final l = _lot;
    final state = '${l?['etat']}';
    return Scaffold(
      appBar: AppBar(title: Text(s.t('mi_lotCode', {'code': widget.code}))),
      body: l == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : EmptyState(posteError(context, _error!)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(children: [
                  Expanded(child: Text(stageText(s, l), style: t.titleLarge)),
                  LotState(state),
                ]),
                const SizedBox(height: 8),
                Text(s.t('mi_weightIn', {'kg': kilos(context, l['poids_g'])})),
                Text(s.t('mi_left', {'kg': kilos(context, l['reste_g'])})),
                if (l['stade'] == 'fini') Text(forKind(s, 'mi_jars', isWax(l), {'n': '${l['pots']}'})),
                // Un poste d'avant la version 0.4.0 ne donne pas la date du lot.
                if (l['cree_au'] != null && l['stade'] != 'fini') ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('mi-label'),
                    onPressed: () => showDialog<void>(context: context, builder: (_) => LotLabelDialog(lot: l)),
                    icon: const Icon(Icons.print_outlined),
                    label: Text(s.t('mi_label')),
                  ),
                ],
                const SizedBox(height: 16),
                Text(s.t('mi_harvests'), style: t.titleMedium),
                for (final r in jsonList(l['recoltes']))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.hive_outlined, color: Brand.gold),
                    title: Text([
                      '${r['origine']}',
                      if (r['ruche'] != null) s.t('mi_hive', {'id': '${r['ruche']}'}),
                    ].join(', ')),
                    subtitle: Text('${r['lot']} · ${dateTime(context, DateTime.tryParse('${r['recolte_le']}T11:00:00Z'), time: false)}'),
                  ),
                if (l['stade'] == 'fini')
                  SaleLabels(
                    // La libération par la qualité change ce qui est proposé.
                    key: ValueKey(state),
                    lot: widget.code,
                    unitLabel: '${l['format'] ?? ''}',
                    canAct: _kWorkshop.contains(poste.role),
                  ),
                // Un poste d'avant la version 0.4.0 ne connaît pas les photos.
                if (l['photos'] != null)
                  LotPhotos(lot: widget.code, photos: jsonList(l['photos']), canAdd: _kMeasure.contains(poste.role), onAdded: _load),
                // Un poste d'avant la version 0.12.0 ne connaît ni les sorties ni les rappels.
                if (l['sorties'] != null) ...[
                  for (final o in jsonList(l['sorties']))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.output, color: Brand.gold),
                      title: Text('${s.t('mi_out_${o['raison']}')} : ${kilos(context, o['poids_g'])} kg'),
                      subtitle: Text([?o['beneficiaire'], ?o['note'], o['par']].join(' · ')),
                    ),
                  if (const {'responsable', 'qualite'}.contains(poste.role) &&
                      poste.pending == null &&
                      l['stade'] != 'fini' &&
                      asInt(l['reste_g']) > 0) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      key: const Key('mi-out'),
                      onPressed: _busy ? null : _out,
                      icon: const Icon(Icons.output),
                      label: Text(s.t('mi_out')),
                    ),
                  ],
                ],
                if (poste.role == 'qualite' && poste.pending == null) ...[
                  const SizedBox(height: 16),
                  if (state == 'en_controle' || state == 'bloque')
                    FilledButton.icon(
                      key: const Key('mi-release'),
                      onPressed: _busy ? null : () => _decide(release: true),
                      icon: const Icon(Icons.verified_outlined),
                      label: Text(s.t('mi_release')),
                    ),
                  const SizedBox(height: 8),
                  if (state == 'en_controle' || state == 'libre')
                    OutlinedButton.icon(
                      key: const Key('mi-block'),
                      onPressed: _busy ? null : () => _decide(release: false),
                      icon: const Icon(Icons.block),
                      label: Text(s.t('mi_block')),
                    ),
                  if (l['sorties'] != null && state != 'rappele') ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      key: const Key('mi-recall'),
                      onPressed: _busy ? null : _recall,
                      icon: const Icon(Icons.campaign_outlined),
                      label: Text(s.t('mi_recallDo')),
                    ),
                  ],
                ],
              ],
            ),
    );
  }
}
