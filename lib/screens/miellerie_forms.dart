// Écrans d'action de la miellerie : réception, extraction, humidité, température, mise en pot. Le
// poste vérifie tout ; ici on aide à ne pas se tromper. Une fiche enregistrée ne s'efface pas :
// chaque action montre d'abord son résumé. Un poids vient d'une balance reliée au poste, ou il est
// tapé à la main et porte alors son motif.
import 'dart:async';
import 'dart:math' show max;

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/capabilities.dart';
import '../core/haptics.dart';
import '../core/json.dart';
import '../core/poste.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

/// Motifs proposés pour une mesure tapée ; gardés en français dans le registre du poste.
const _kScaleReason = 'Balance non reliée au logiciel';
const _kReadingReason = "Lecture à la main de l'appareil";

String posteError(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is PosteRefused) {
    final m = e.message;
    if (e.status == 404 || e.status == 405) return s.t('mi_tooOld');
    return m == null ? s.t('mi_broken') : AppScope.of(context).messages.tr(m);
  }
  return s.t(e is PosteUnreachable ? 'mi_unreachable' : 'mi_broken');
}

/// Un poste d'avant la cire ne donne pas de filière : tout y est du miel.
bool isWax(Map<String, dynamic> m) => m['filiere'] == 'cire';

/// Texte propre à la cire quand il en faut un autre que pour le miel.
String forKind(S s, String key, bool wax, [Map<String, String> vars = const {}]) => s.t(wax ? '${key}_wax' : key, vars);

String stageText(S s, Map<String, dynamic> l) => isWax(l) && l['stade'] == 'reception'
    ? s.t('mi_matter_${l['matiere']}')
    : forKind(s, 'mi_stage_${l['stade']}', isWax(l));

String kilos(BuildContext context, dynamic grams) => formatFixed(asInt(grams), 3, S.of(context).lang);

/// Page ouverte pendant une connexion : elle se ferme si la connexion se termine.
class PosteSessionPage extends StatefulWidget {
  const PosteSessionPage({super.key, required this.child});
  final Widget child;
  @override
  State<PosteSessionPage> createState() => _PosteSessionPageState();
}

class _PosteSessionPageState extends State<PosteSessionPage> {
  @override
  void initState() {
    super.initState();
    poste.addListener(_check);
  }

  @override
  void dispose() {
    poste.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (!mounted || poste.me != null) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final nav = Navigator.of(context);
    nav.popUntil((r) => r == route);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => poste.touch(),
        child: widget.child,
      );
}

Future<T?> openPostePage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => PosteSessionPage(child: page)));

/// Lit un code avec la caméra et le rend.
class PosteScanPage extends StatefulWidget {
  const PosteScanPage({super.key});
  @override
  State<PosteScanPage> createState() => _PosteScanPageState();
}

class _PosteScanPageState extends State<PosteScanPage> {
  final _cam = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode, BarcodeFormat.dataMatrix, BarcodeFormat.code128],
  );
  bool _done = false;

  @override
  void dispose() {
    unawaited(_cam.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(S.of(context).t('mi_scan'))),
        body: MobileScanner(
          controller: _cam,
          onDetect: (c) {
            final v = c.barcodes.map((b) => b.rawValue ?? '').where((v) => v.isNotEmpty).firstOrNull;
            if (v == null || _done) return;
            _done = true;
            Haptics.success(context);
            Navigator.pop(context, v);
          },
          errorBuilder: (context, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(S.of(context).t('scanCameraError'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
            ),
          ),
        ),
      );
}

Future<String?> scanCode(BuildContext context) =>
    Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const PosteScanPage()));

/// Champ de saisie ; avec [scan], le code peut être lu par la caméra.
class _Field extends StatelessWidget {
  const _Field(this.id, this.controller, this.label, {this.number = false, this.scan = false, this.onSubmitted});
  final String id;
  final TextEditingController controller;
  final String label;
  final bool number;
  final bool scan;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          key: Key('mi-$id'),
          controller: controller,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
          textCapitalization: number ? TextCapitalization.none : TextCapitalization.sentences,
          onChanged: (_) => poste.touch(),
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: scan && DeviceCaps.of(context).cameraScan
                ? IconButton(
                    tooltip: S.of(context).t('mi_scan'),
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: () async {
                      final v = await scanCode(context);
                      if (v == null) return;
                      controller.text = v.trim();
                      onSubmitted?.call(v.trim());
                    },
                  )
                : null,
          ),
        ),
      );
}

/// Résumé, enregistrement, puis réponse du poste. La fiche se ferme quand c'est fait.
abstract class _FormState<W extends StatefulWidget> extends State<W> {
  bool _busy = false;
  String? _error;

  String get title;
  List<Widget> fields(BuildContext context);

  /// Demande à envoyer et lignes du résumé ; null si un champ manque.
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context);

  /// Miel ou cire : les deux ne se mélangent jamais.
  bool wax = false;

  /// Commence par la seule filière présente parmi les lots qui peuvent servir.
  void startKind(List<Map<String, dynamic>> lots) => wax = lots.isNotEmpty && lots.every(isWax);

  Widget kindChoice(VoidCallback clear) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SegmentedButton<bool>(
          key: const Key('mi-kind'),
          segments: [
            ButtonSegment(value: false, label: Text(S.of(context).t('mi_honey')), icon: const Icon(Icons.water_drop_outlined)),
            ButtonSegment(value: true, label: Text(S.of(context).t('mi_wax')), icon: const Icon(Icons.hexagon_outlined)),
          ],
          selected: {wax},
          onSelectionChanged: (v) => setState(() {
            wax = v.first;
            clear();
          }),
        ),
      );

  bool bothKinds(List<Map<String, dynamic>> lots) => lots.any(isWax) && !lots.every(isWax);

  /// Dernière valeur lue sur une balance ou une sonde : son texte dans le champ et le nom de la machine.
  (String, String)? _read;

  Map<String, dynamic> measure(int value, TextEditingController reason, {String? scale}) =>
      {'valeur': value, if (scale != null) 'appareil': scale else 'motif': reason.text.trim()};

  /// Valeur lue sur une machine : corrigée à la main après la lecture, elle redevient une saisie avec son motif.
  Map<String, dynamic> weighed(int value, TextEditingController weight, TextEditingController reason) =>
      measure(value, reason, scale: _read?.$1 == weight.text ? _read?.$2 : null);

  Widget scaleFor(TextEditingController weight) => ScaleButton(onRead: (g, name) {
        weight.text = formatFixed(g, 3, S.of(context).lang);
        setState(() => _read = (weight.text, name));
      });

  Future<void> _submit() async {
    final s = S.of(context);
    final r = request(context);
    if (r == null) {
      Haptics.error(context);
      setState(() => _error = s.t('mi_fill'));
      return;
    }
    final (path, body, lines) = r;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.t('mi_check')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lines)
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(l, style: Theme.of(c).textTheme.bodyLarge)),
              const SizedBox(height: 6),
              Text(s.t('mi_checkHelp'), style: Theme.of(c).textTheme.bodySmall),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('mi_fix'))),
          FilledButton(key: const Key('mi-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('mi_save'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final answer = await poste.act(path, body);
      if (!mounted) return;
      setState(() => _busy = false);
      await showPosteResult(context, answer);
      // La connexion a pu finir pendant la lecture : la fiche est alors déjà fermée.
      if (mounted && ModalRoute.of(context)?.isCurrent == true) nav.pop();
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      // Réponse perdue : l'accueil propose de renvoyer exactement la même action.
      if (poste.me != null && poste.pending != null) {
        messenger.showSnackBar(SnackBar(content: Text(posteError(context, e))));
        nav.pop();
        return;
      }
      setState(() => _error = posteError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...fields(context),
          if (_error != null)
            Container(
              key: const Key('mi-error'),
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: toneColor(context, Tone.bad), borderRadius: BorderRadius.circular(12)),
              child: Text(_error!),
            ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('mi-save'),
            onPressed: _busy ? null : _submit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: _busy
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(s.t('mi_save')),
            ),
          ),
        ],
      ),
    );
  }
}

/// Réponse du poste : code du lot en grand, et avis de la mesure s'il y en a un.
Future<void> showPosteResult(BuildContext context, Map<String, dynamic> answer) {
  final s = S.of(context);
  final advice = answer['avis'] as String?;
  final lot = advice == null ? answer : jsonMap(answer['lot']);
  final stage = '${lot['stade']}';
  advice == 'bloque' ? Haptics.error(context) : Haptics.success(context);
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      key: const Key('mi-result'),
      icon: Icon(
        switch (advice) { 'bloque' => Icons.block, 'alerte' => Icons.warning_amber, _ => Icons.check_circle_outline },
        size: 48,
        color: Brand.gold,
      ),
      title: Text(s.t('mi_done'), textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lot['code'] != null) Text('${lot['code']}', style: Theme.of(c).textTheme.displaySmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          if (advice != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: toneColor(c, switch (advice) { 'bloque' => Tone.bad, 'alerte' => Tone.warn, _ => Tone.ok }),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(s.t('mi_v_$advice'), textAlign: TextAlign.center),
            )
          else if (stage != 'fini' && lot['etat'] == 'en_controle')
            Text(s.t('mi_writeCode'), textAlign: TextAlign.center),
        ],
      ),
      actions: [FilledButton(key: const Key('mi-ok'), onPressed: () => Navigator.pop(c), child: Text(s.t('close')))],
    ),
  );
}

/// Code du lot lu sur son étiquette, ou du lot présent dans le contenant scanné.
Future<String?> lotByScan(String scanned, List<Map<String, dynamic>> lots) async {
  final code = scanned.trim();
  if (lots.any((l) => l['code'] == code.toUpperCase())) return code.toUpperCase();
  return (await poste.lotIn(code))?['code'] as String?;
}

bool _usable(Map<String, dynamic> l) => l['etat'] != 'bloque' && l['etat'] != 'rappele' && asInt(l['reste_g']) > 0;

String _lotLine(BuildContext context, Map<String, dynamic> l) {
  final s = S.of(context);
  return '${stageText(s, l)} · ${s.t('mi_left', {'kg': kilos(context, l['reste_g'])})}';
}

/// « Lire la balance », ou la sonde de température : visible seulement si le poste en a une.
class ScaleButton extends StatefulWidget {
  const ScaleButton({super.key, required this.onRead, this.thermometer = false});
  final void Function(int value, String name) onRead;
  final bool thermometer;
  @override
  State<ScaleButton> createState() => _ScaleButtonState();
}

class _ScaleButtonState extends State<ScaleButton> {
  List<Map<String, dynamic>> _scales = const [];
  String? _note;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Un poste plus ancien ne connaît pas les balances : la saisie à la main reste.
    unawaited(_load().then((l) => mounted ? setState(() => _scales = l) : null, onError: (_) {}));
  }

  Future<List<Map<String, dynamic>>> _load() async =>
      [for (final m in jsonList((await poste.get('/v1/machines'))['machines'])) if (_fits(m)) m];

  /// Avant la version 0.11.0, le poste ne disait pas le genre et ne connaissait que la balance Ohaus.
  bool _fits(Map<String, dynamic> m) => widget.thermometer
      ? m['genre'] == 'sonde' && m['mesure'] == 'temperature'
      : m['genre'] == 'balance' || (m['genre'] == null && m['langue'] == 'ohaus');

  int _value(Map<String, dynamic> m) => asInt(m[widget.thermometer ? 'dixiemes' : 'poids_g']);

  String _t(String key) => S.of(context).t(widget.thermometer ? '${key}_temp' : key);

  Future<void> _pressed() async {
    setState(() => _busy = true);
    try {
      final scales = await _load();
      if (!mounted) return;
      final chosen = scales.length == 1 ? scales.single : await _choose(scales);
      if (chosen == null || !mounted) return;
      final g = _value(chosen);
      if (g <= 0) {
        Haptics.error(context);
        setState(() => _note = _t('mi_scaleNotYet'));
        return;
      }
      Haptics.tap(context);
      setState(() => _note = null);
      widget.onRead(g, '${chosen['nom']}');
    } catch (e) {
      if (mounted) setState(() => _note = posteError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Map<String, dynamic>?> _choose(List<Map<String, dynamic>> scales) => showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => SimpleDialog(
          title: Text(_t('mi_scaleWhich')),
          children: [
            for (final m in scales)
              ListTile(
                key: Key('mi-scale-${m['id']}'),
                title: Text('${m['nom']}'),
                subtitle: Text(_value(m) <= 0
                    ? _t('mi_scaleNotYet')
                    : widget.thermometer
                        ? '${formatFixed(_value(m), 1, S.of(c).lang)} °C'
                        : '${m['poids_g']} g'),
                onTap: () => Navigator.pop(c, m),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_scales.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            key: const Key('mi-scale'),
            icon: Icon(widget.thermometer ? Icons.thermostat : Icons.scale_outlined),
            label: Text(_t('mi_scaleRead')),
            onPressed: _busy ? null : _pressed,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_note ?? _t('mi_scaleHelp'), style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------- Réception

class ReceptionForm extends StatefulWidget {
  const ReceptionForm({super.key, this.wax = false});

  /// Le poste sait aussi recevoir la cire.
  final bool wax;
  @override
  State<ReceptionForm> createState() => _ReceptionFormState();
}

class _ReceptionFormState extends _FormState<ReceptionForm> {
  final _name = TextEditingController();
  final _hive = TextEditingController();
  final _container = TextEditingController();
  final _weight = TextEditingController();
  final _why = TextEditingController(text: _kScaleReason);
  String _type = 'rucher';
  String? _matter;
  DateTime? _date;

  @override
  void dispose() {
    for (final c in [_name, _hive, _container, _weight, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get title => S.of(context).t('mi_a_receive');

  String? get _day => _date?.toIso8601String().substring(0, 10);

  @override
  List<Widget> fields(BuildContext context) {
    final s = S.of(context);
    final apiary = _type == 'rucher';
    return [
      if (widget.wax) kindChoice(() => _matter = null),
      if (wax) ...[
        Text(s.t('mi_matter'), style: Theme.of(context).textTheme.titleMedium),
        RadioGroup<String>(
          groupValue: _matter,
          onChanged: (v) => setState(() => _matter = v),
          child: Column(
            children: [
              for (final m in const ['opercules', 'cadres'])
                RadioListTile<String>(
                  key: Key('mi-matter-$m'),
                  contentPadding: EdgeInsets.zero,
                  value: m,
                  title: Text(s.t('mi_is_$m')),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      Text(s.t('mi_from'), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'rucher', label: Text(s.t('mi_fromApiary')), icon: const Icon(Icons.hive_outlined)),
          ButtonSegment(value: 'producteur', label: Text(s.t('mi_fromProducer')), icon: const Icon(Icons.agriculture_outlined)),
        ],
        selected: {_type},
        onSelectionChanged: (v) => setState(() => _type = v.first),
      ),
      _Field('name', _name, s.t(apiary ? 'mi_apiaryName' : 'mi_producerName')),
      if (apiary) _Field('hive', _hive, s.t('mi_hiveId')),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        key: const Key('mi-date'),
        icon: const Icon(Icons.event_outlined),
        label: Text(_date == null ? s.t('mi_pickDate') : '${s.t('mi_harvestDate')} : ${dateTime(context, _noon(_date!), time: false)}'),
        onPressed: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
            context: context,
            initialDate: _date ?? now,
            firstDate: DateTime(now.year - 1),
            lastDate: now,
          );
          if (d != null && mounted) setState(() => _date = d);
        },
      ),
      _Field('container', _container, s.t('mi_container'), scan: true),
      _Field('weight', _weight, s.t('mi_netWeight'), number: true),
      scaleFor(_weight),
      _Field('why', _why, s.t('mi_why')),
    ];
  }

  @override
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context) {
    final s = S.of(context);
    final g = parseFixed(_weight.text, 3);
    final name = _name.text.trim(), container = _container.text.trim(), day = _day;
    final hive = _type == 'rucher' ? _hive.text.trim() : '';
    if (g == null || g == 0 || name.isEmpty || container.isEmpty || day == null || _why.text.trim().isEmpty || (wax && _matter == null)) {
      return null;
    }
    return (
      '/v1/receptions',
      {
        if (wax) 'matiere': _matter,
        'origine_type': _type,
        'origine': name,
        if (hive.isNotEmpty) 'ruche': hive,
        'recolte_le': day,
        'contenant': container,
        'poids': weighed(g, _weight, _why),
      },
      [
        if (wax) s.t('mi_is_$_matter'),
        '${s.t(_type == 'rucher' ? 'mi_fromApiary' : 'mi_fromProducer')} : $name${hive.isEmpty ? '' : ', ${s.t('mi_hive', {'id': hive})}'}',
        '${s.t('mi_harvestDate')} : ${dateTime(context, _noon(_date!), time: false)}',
        '${s.t('mi_container')} : $container',
        '${kilos(context, g)} kg',
      ],
    );
  }
}

/// Jour choisi, à midi en temps universel : le même jour s'affiche partout.
DateTime _noon(DateTime d) => DateTime.utc(d.year, d.month, d.day, 11);

// ---------------------------------------------------------------------------- Extraction

class ExtractionForm extends StatefulWidget {
  const ExtractionForm({super.key, required this.lots});
  final List<Map<String, dynamic>> lots;
  @override
  State<ExtractionForm> createState() => _ExtractionFormState();
}

class _ExtractionFormState extends _FormState<ExtractionForm> {
  final _chosen = <String>{};
  final _container = TextEditingController();
  final _weight = TextEditingController();
  final _why = TextEditingController(text: _kScaleReason);

  @override
  void dispose() {
    for (final c in [_container, _weight, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get title => forKind(S.of(context), 'mi_a_extract', wax);

  late final _all = widget.lots.where((l) => l['stade'] == 'reception' && _usable(l)).toList();

  @override
  void initState() {
    super.initState();
    startKind(_all);
  }

  @override
  List<Widget> fields(BuildContext context) {
    final s = S.of(context);
    final lots = _all.where((l) => isWax(l) == wax).toList();
    return [
      if (bothKinds(_all)) kindChoice(_chosen.clear),
      Text(forKind(s, 'mi_chooseReceptions', wax), style: Theme.of(context).textTheme.titleMedium),
      if (lots.isEmpty) EmptyState(s.t('mi_noReceptions')),
      for (final l in lots)
        CheckboxListTile(
          key: Key('mi-pick-${l['code']}'),
          contentPadding: EdgeInsets.zero,
          value: _chosen.contains(l['code']),
          title: Text('${l['code']}'),
          subtitle: Text(wax ? _lotLine(context, l) : s.t('mi_left', {'kg': kilos(context, l['reste_g'])})),
          onChanged: (v) => setState(() => v == true ? _chosen.add('${l['code']}') : _chosen.remove(l['code'])),
        ),
      _Field('container', _container, s.t('mi_containerNew'), scan: true),
      _Field('weight', _weight, forKind(s, 'mi_honeyWeight', wax), number: true),
      scaleFor(_weight),
      _Field('why', _why, s.t('mi_why')),
    ];
  }

  @override
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context) {
    final s = S.of(context);
    final g = parseFixed(_weight.text, 3);
    final container = _container.text.trim();
    if (g == null || g == 0 || container.isEmpty || _chosen.isEmpty || _why.text.trim().isEmpty) return null;
    final codes = _chosen.toList()..sort();
    return (
      '/v1/extractions',
      {'receptions': codes, 'contenant': container, 'miel': weighed(g, _weight, _why)},
      [
        '${forKind(s, 'mi_chooseReceptions', wax)} : ${codes.join(', ')}',
        '${s.t('mi_container')} : $container',
        '${forKind(s, 'mi_honeyWeight', wax)} : ${kilos(context, g)}',
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Transvasement

class TransferForm extends StatefulWidget {
  const TransferForm({super.key, required this.lots});
  final List<Map<String, dynamic>> lots;
  @override
  State<TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends _FormState<TransferForm> {
  /// Poids versé de chaque lot choisi ; proposé : tout ce qui reste.
  final _poured = <String, TextEditingController>{};
  final _container = TextEditingController();
  final _weight = TextEditingController();
  final _why = TextEditingController(text: _kScaleReason);

  @override
  void dispose() {
    for (final c in [..._poured.values, _container, _weight, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get title => forKind(S.of(context), 'mi_a_transfer', wax);

  late final _all = widget.lots.where((l) => l['stade'] == 'vrac' && _usable(l)).toList();

  @override
  void initState() {
    super.initState();
    startKind(_all);
  }

  void _forget(Iterable<TextEditingController> fields) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final c in fields) {
          c.dispose();
        }
      });

  @override
  List<Widget> fields(BuildContext context) {
    final s = S.of(context);
    final lots = _all.where((l) => isWax(l) == wax).toList();
    return [
      if (bothKinds(_all))
        kindChoice(() {
          _forget(_poured.values.toList());
          _poured.clear();
        }),
      Text(forKind(s, 'mi_chooseBulk', wax), style: Theme.of(context).textTheme.titleMedium),
      if (lots.isEmpty) EmptyState(s.t('mi_noLotHere')),
      for (final l in lots) ...[
        CheckboxListTile(
          key: Key('mi-pick-${l['code']}'),
          contentPadding: EdgeInsets.zero,
          value: _poured.containsKey(l['code']),
          title: Text('${l['code']}'),
          subtitle: Text(s.t('mi_left', {'kg': kilos(context, l['reste_g'])})),
          onChanged: (v) => setState(() {
            final code = '${l['code']}';
            if (v == true) {
              _poured[code] = TextEditingController(text: kilos(context, l['reste_g']));
            } else {
              _forget([?_poured.remove(code)]);
            }
          }),
        ),
        if (_poured['${l['code']}'] case final c?)
          _Field('pour-${l['code']}', c, s.t('mi_poured', {'code': '${l['code']}'}), number: true),
      ],
      _Field('container', _container, s.t('mi_containerNew'), scan: true),
      _Field('weight', _weight, forKind(s, 'mi_honeyWeight', wax), number: true),
      scaleFor(_weight),
      _Field('why', _why, s.t('mi_why')),
    ];
  }

  @override
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context) {
    final s = S.of(context);
    final g = parseFixed(_weight.text, 3);
    final container = _container.text.trim();
    final poured = {for (final code in _poured.keys.toList()..sort()) code: parseFixed(_poured[code]!.text, 3) ?? 0};
    if (g == null || g == 0 || container.isEmpty || poured.isEmpty || poured.containsValue(0) || _why.text.trim().isEmpty) {
      return null;
    }
    return (
      '/v1/transvasements',
      {
        'sources': [for (final e in poured.entries) {'lot': e.key, 'poids_g': e.value}],
        'contenant': container,
        'obtenu': weighed(g, _weight, _why),
      },
      [
        for (final e in poured.entries) '${e.key} : ${kilos(context, e.value)} kg',
        '${s.t('mi_container')} : $container',
        '${forKind(s, 'mi_honeyWeight', wax)} : ${kilos(context, g)}',
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Choix d'un lot

class _LotPicker extends StatefulWidget {
  const _LotPicker({required this.lots, required this.value, required this.onPick, required this.empty});
  final List<Map<String, dynamic>> lots;
  final String? value;
  final ValueChanged<Map<String, dynamic>> onPick;
  final String empty;
  @override
  State<_LotPicker> createState() => _LotPickerState();
}

class _LotPickerState extends State<_LotPicker> {
  final _container = TextEditingController();
  String? _note;

  @override
  void dispose() {
    _container.dispose();
    super.dispose();
  }

  Future<void> _find(String code) async {
    if (code.trim().isEmpty) return;
    try {
      final found = await lotByScan(code, widget.lots);
      if (!mounted) return;
      final lot = widget.lots.where((l) => l['code'] == found).firstOrNull;
      setState(() => _note = lot == null ? S.of(context).t('mi_notHere') : null);
      if (lot != null) widget.onPick(lot);
    } catch (e) {
      if (mounted) setState(() => _note = posteError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (widget.lots.isEmpty) return EmptyState(widget.empty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('mi_chooseLot'), style: Theme.of(context).textTheme.titleMedium),
        RadioGroup<String>(
          groupValue: widget.value,
          onChanged: (code) => widget.onPick(widget.lots.firstWhere((l) => l['code'] == code)),
          child: Column(
            children: [
              for (final l in widget.lots)
                RadioListTile<String>(
                  key: Key('mi-pick-${l['code']}'),
                  contentPadding: EdgeInsets.zero,
                  value: '${l['code']}',
                  title: Text('${l['code']}'),
                  subtitle: Text(_lotLine(context, l)),
                ),
            ],
          ),
        ),
        _Field('find', _container, s.t('mi_findLot'), scan: true, onSubmitted: _find),
        if (_note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_note!)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Mesures

class MeasureForm extends StatefulWidget {
  const MeasureForm({super.key, required this.lots, required this.humidity});
  final List<Map<String, dynamic>> lots;
  final bool humidity;
  @override
  State<MeasureForm> createState() => _MeasureFormState();
}

class _MeasureFormState extends _FormState<MeasureForm> {
  final _value = TextEditingController();
  final _why = TextEditingController(text: _kReadingReason);
  String? _lot;

  @override
  void dispose() {
    _value.dispose();
    _why.dispose();
    super.dispose();
  }

  @override
  String get title => S.of(context).t(widget.humidity ? 'mi_a_humidity' : 'mi_a_temperature');

  @override
  List<Widget> fields(BuildContext context) {
    final s = S.of(context);
    return [
      _LotPicker(
        // L'humidité se mesure sur le miel extrait, même bloqué (nouvelle mesure).
        lots: widget.lots.where((l) => !widget.humidity || (l['stade'] != 'reception' && !isWax(l))).toList(),
        value: _lot,
        empty: s.t('mi_noLotHere'),
        onPick: (l) => setState(() => _lot = '${l['code']}'),
      ),
      _Field('value', _value, s.t(widget.humidity ? 'mi_humidityValue' : 'mi_temperatureValue'), number: true),
      if (!widget.humidity)
        ScaleButton(
          thermometer: true,
          onRead: (v, name) {
            _value.text = formatFixed(v, 1, s.lang);
            setState(() => _read = (_value.text, name));
          },
        ),
      _Field('why', _why, s.t('mi_why')),
    ];
  }

  @override
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context) {
    final s = S.of(context);
    final v = parseFixed(_value.text, 1);
    if (v == null || v == 0 || v > 1000 || _lot == null || _why.text.trim().isEmpty) return null;
    return (
      widget.humidity ? '/v1/humidites' : '/v1/temperatures',
      {'lot': _lot, 'mesure': weighed(v, _value, _why)},
      [
        s.t('mi_lotCode', {'code': _lot!}),
        '$title : ${formatFixed(v, 1, s.lang)} ${widget.humidity ? '%' : '°C'}',
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Sortie

/// Don, échantillon ou perte pris dans un contenant. Une vente passe par la plateforme.
class OutForm extends StatefulWidget {
  const OutForm({super.key, required this.lot});
  final Map<String, dynamic> lot;
  @override
  State<OutForm> createState() => _OutFormState();
}

class _OutFormState extends _FormState<OutForm> {
  final _who = TextEditingController();
  final _note = TextEditingController();
  final _weight = TextEditingController();
  final _why = TextEditingController(text: _kScaleReason);

  /// Un don demande un lot libéré et la décision du responsable.
  late final _reasons = [
    if (widget.lot['etat'] != 'rappele') 'echantillon',
    if (widget.lot['etat'] == 'libre' && poste.role == 'responsable') 'don',
    'perte',
  ];
  late String _reason = _reasons.first;

  @override
  void dispose() {
    for (final c in [_who, _note, _weight, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get title => S.of(context).t('mi_out');

  @override
  List<Widget> fields(BuildContext context) {
    final s = S.of(context);
    return [
      Text('${s.t('mi_lotCode', {'code': '${widget.lot['code']}'})} · ${_lotLine(context, widget.lot)}'),
      const SizedBox(height: 12),
      Text(s.t('mi_outHelp')),
      RadioGroup<String>(
        groupValue: _reason,
        onChanged: (v) => setState(() => _reason = v ?? _reason),
        child: Column(
          children: [
            for (final r in _reasons)
              RadioListTile<String>(
                key: Key('mi-out-$r'),
                contentPadding: EdgeInsets.zero,
                value: r,
                title: Text(s.t('mi_out_$r')),
              ),
          ],
        ),
      ),
      if (_reason != 'perte') _Field('who', _who, s.t('mi_outWho')),
      _Field('note', _note, s.t(_reason == 'perte' ? 'mi_outWhy' : 'mi_outNote')),
      _Field('weight', _weight, s.t('mi_outWeight'), number: true),
      scaleFor(_weight),
      _Field('why', _why, s.t('mi_why')),
    ];
  }

  @override
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context) {
    final s = S.of(context);
    final g = parseFixed(_weight.text, 3);
    final who = _reason == 'perte' ? '' : _who.text.trim(), note = _note.text.trim();
    if (g == null || g == 0 || _why.text.trim().isEmpty || (_reason == 'perte' ? note : who).isEmpty) return null;
    return (
      '/v1/sorties',
      {
        'lot': widget.lot['code'],
        'raison': _reason,
        'poids': weighed(g, _weight, _why),
        if (who.isNotEmpty) 'beneficiaire': who,
        if (note.isNotEmpty) 'note': note,
      },
      [
        s.t('mi_lotCode', {'code': '${widget.lot['code']}'}),
        '${s.t('mi_out_$_reason')} : ${kilos(context, g)} kg',
        if (who.isNotEmpty) who,
        if (note.isNotEmpty) note,
      ],
    );
  }
}

// ---------------------------------------------------------------------------- Mise en pot

class JarringForm extends StatefulWidget {
  const JarringForm({super.key, required this.lots, required this.formats, this.format});
  final List<Map<String, dynamic>> lots;
  final List<Map<String, dynamic>> formats;

  /// Format déjà choisi, quand on part d'un ordre de production.
  final int? format;
  @override
  State<JarringForm> createState() => _JarringFormState();
}

class _JarringFormState extends _FormState<JarringForm> {
  final _jar = TextEditingController();
  final _jarFocus = FocusNode();
  final _loss = TextEditingController();
  final _why = TextEditingController(text: _kScaleReason);

  /// Poids de chaque pot, et la balance qui l'a donné.
  final _jars = <(int, String?)>[];
  String? _lot;
  late int? _format = widget.format;
  String? _note;

  @override
  void dispose() {
    for (final c in [_jar, _loss, _why]) {
      c.dispose();
    }
    _jarFocus.dispose();
    super.dispose();
  }

  @override
  String get title => forKind(S.of(context), 'mi_a_jar', wax);

  late final _all = widget.lots.where((l) => l['stade'] == 'vrac' && l['etat'] == 'libre' && _usable(l)).toList();

  @override
  void initState() {
    super.initState();
    startKind(_all);
    final asked = widget.formats.where((f) => asInt(f['id']) == widget.format).firstOrNull;
    if (asked != null) wax = isWax(asked);
  }

  int get _total => _jars.fold(0, (a, b) => a + b.$1);

  void _add(Map<String, dynamic> f, {int? read, String? scale}) {
    final s = S.of(context);
    final g = read ?? parseFixed(_jar.text, 0);
    setState(() {
      if (g == null) {
        _note = s.t('mi_fill');
      } else if ((g - asInt(f['poids_net_g'])).abs() > asInt(f['tolerance_g'])) {
        Haptics.error(context);
        _note = forKind(s, 'mi_jarOut', wax, {'g': '$g'});
      } else {
        Haptics.tap(context);
        _note = null;
        _jars.add((g, scale));
      }
    });
    _jar.clear();
    _jarFocus.requestFocus();
  }

  @override
  List<Widget> fields(BuildContext context) {
    final s = S.of(context);
    final format = widget.formats.where((f) => asInt(f['id']) == _format).firstOrNull;
    final formats = widget.formats.where((f) => isWax(f) == wax).toList();
    // Un ordre, ou des pots déjà pesés, fixent la filière.
    final choice = widget.format == null && _jars.isEmpty && bothKinds([..._all, ...widget.formats])
        ? kindChoice(() => _lot = _format = null)
        : null;
    if (formats.isEmpty) return [?choice, EmptyState(forKind(s, 'mi_noFormats', wax))];
    return [
      ?choice,
      _LotPicker(
        lots: _all.where((l) => isWax(l) == wax).toList(),
        value: _lot,
        empty: forKind(s, 'mi_noFree', wax),
        onPick: (l) => setState(() => _lot = '${l['code']}'),
      ),
      const SizedBox(height: 16),
      Text(forKind(s, 'mi_format', wax), style: Theme.of(context).textTheme.titleMedium),
      RadioGroup<int>(
        groupValue: _format,
        // Les pots déjà pesés appartiennent au format choisi.
        onChanged: (v) => _jars.isEmpty ? setState(() => _format = v) : null,
        child: Column(
          children: [
            for (final f in formats)
              RadioListTile<int>(
                key: Key('mi-format-${f['id']}'),
                contentPadding: EdgeInsets.zero,
                enabled: _jars.isEmpty,
                value: asInt(f['id']),
                title: Text(s.t('mi_formatLine', {
                  'name': '${f['nom']}',
                  'net': '${f['poids_net_g']}',
                  'tol': '${f['tolerance_g']}',
                })),
              ),
          ],
        ),
      ),
      if (format != null) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('mi-jar'),
                  controller: _jar,
                  focusNode: _jarFocus,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => poste.touch(),
                  onSubmitted: (_) => _add(format),
                  decoration: InputDecoration(labelText: forKind(s, 'mi_jarWeight', wax)),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(key: const Key('mi-jar-add'), onPressed: () => _add(format), child: Text(s.t('mi_add'))),
            ],
          ),
        ),
        ScaleButton(onRead: (g, name) => _add(format, read: g, scale: name)),
        if (_note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_note!)),
        const SizedBox(height: 12),
        Text(forKind(s, 'mi_jarTotal', wax, {'n': '${_jars.length}', 'kg': kilos(context, _total)}), style: Theme.of(context).textTheme.titleMedium),
        Wrap(
          spacing: 6,
          children: [
            for (final (i, (g, _)) in _jars.indexed)
              InputChip(label: Text('${i + 1} : $g g'), onDeleted: () => setState(() => _jars.removeAt(i))),
          ],
        ),
      ],
      _Field('loss', _loss, forKind(s, 'mi_loss', wax), number: true),
      _Field('why', _why, s.t('mi_why')),
    ];
  }

  @override
  (String, Map<String, dynamic>, List<String>)? request(BuildContext context) {
    final s = S.of(context);
    final loss = parseFixed(_loss.text, 0);
    if (loss == null || _lot == null || _format == null || _jars.isEmpty || _why.text.trim().isEmpty) return null;
    final format = widget.formats.firstWhere((f) => asInt(f['id']) == _format);
    final left = asInt(widget.lots.firstWhere((l) => l['code'] == _lot)['reste_g']) - _total - loss;
    return (
      '/v1/mises-en-pot',
      {'lot': _lot, 'format': _format, 'pots': [for (final (g, scale) in _jars) measure(g, _why, scale: scale)], 'perte_g': loss},
      [
        s.t('mi_lotCode', {'code': _lot!}),
        '${format['nom']}',
        forKind(s, 'mi_jarTotal', wax, {'n': '${_jars.length}', 'kg': kilos(context, _total)}),
        '${forKind(s, 'mi_loss', wax)} : $loss',
        '${s.t('mi_lotCode', {'code': _lot!})} : ${s.t('mi_left', {'kg': kilos(context, max(0, left))})}',
      ],
    );
  }
}
