// Services vendus : planification par l'équipe, puis interventions du technicien ou du formateur
// avec preuve de réalisation (tâches, code du client, signature, photo, compte-rendu).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';

const kServicePlanRoles = {'admin', 'shop_manager', 'operations_manager'};
const kIntervenerRoles = {'field_technician', 'trainer'};
const kInterventionRoles = {...kServicePlanRoles, ...kIntervenerRoles};

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');

String interventionStatus(Map<String, dynamic> v) {
  if (v.isEmpty) return 'toPlan';
  if (v['completed_at'] != null) return 'done';
  if ('${v['reschedule_request'] ?? ''}'.isNotEmpty) return 'reschedule';
  return v['client_confirmed_at'] != null ? 'confirmed' : 'waiting';
}

class InterventionsScreen extends StatelessWidget {
  const InterventionsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).t('iv_title'))),
    body: RemotePage<(bool, Map<String, dynamic>)>(
      load: (api) async {
        final plans = kServicePlanRoles.contains((await api.me()).role);
        return (plans, jsonMap(await api.fn(plans ? 'svcTeamList' : 'svcMine', {})));
      },
      isEmpty: (d) => d.$2['ready'] != true || jsonList(d.$2['items']).isEmpty,
      emptyText: 'iv_empty',
      emptyIcon: Icons.event_available_outlined,
      builder: (context, d, reload) => [
        for (final it in jsonList(d.$2['items']))
          d.$1 ? _plan(context, it, jsonList(d.$2['interveners']), reload) : _mine(context, it, reload),
      ],
    ),
  );

  Widget _card(BuildContext context, {required String title, required String status, required List<Widget> children}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          Text(S.of(context).t('iv_s_$status'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ...children,
        ],
      ),
    ),
  );

  Widget _plan(BuildContext context, Map<String, dynamic> it, List<Map<String, dynamic>> people, Future<void> Function() reload) {
    final s = S.of(context);
    final v = jsonMap(it['intervention']);
    final o = jsonMap(it['order']);
    final id = '${it['order_item_id']}';
    return _card(
      context,
      title: '${it['product_name'] ?? ''}',
      status: interventionStatus(v),
      children: [
        Text([for (final x in [o['order_number'], o['customer_name']]) if (x != null) '$x'].join(' · ')),
        if (v.isNotEmpty) Text('${dateTime(context, _date(v['scheduled_at']))} · ${v['place'] ?? ''} · ${v['intervener_name'] ?? ''}'),
        if ('${v['reschedule_request'] ?? ''}'.isNotEmpty) Text(s.t('iv_asked', {'t': '${v['reschedule_request']}'})),
        if (v['code_locked'] == true) Text(s.t('iv_locked')),
        if (v.isNotEmpty && v['completed_at'] == null) InterventionTasks(itemId: id, tasks: jsonList(v['checklist']), onChanged: reload),
        if (v['completed_at'] == null)
          people.isEmpty
              ? Text(s.t('iv_nobody'))
              : ActionButton(
                  key: Key('iv-plan-$id'),
                  label: s.t(v.isEmpty ? 'iv_plan' : 'iv_replan'),
                  icon: Icons.edit_calendar_outlined,
                  onPressed: () async {
                    final a = await askSheet(context, title: s.t('iv_plan'), fields: [
                      AskField('scheduled_at', s.t('iv_when'), kind: AskKind.dateTime, initial: _date(v['scheduled_at'])?.toLocal()),
                      AskField('place', s.t('iv_place'), initial: v['place'] ?? o['shipping_address'], min: 2, max: 300),
                      AskField('intervener', s.t('iv_who'), kind: AskKind.choice, initial: v['intervener'], options: [
                        for (final p in people) ('${p['id']}', '${p['name']} · ${s.t('role_${p['role']}')}'),
                      ]),
                    ]);
                    if (a == null || !context.mounted) return;
                    if (await runAction(context, (api) => api.fn('svcPlan', {'order_item_id': id, ...a}), done: s.t('iv_planned'))) await reload();
                  },
                ),
      ],
    );
  }

  Widget _mine(BuildContext context, Map<String, dynamic> v, Future<void> Function() reload) {
    final s = S.of(context);
    final phone = '${v['customer_phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9+]'), '');
    final done = v['completed_at'] != null;
    final tasks = jsonList(v['checklist']);
    return _card(
      context,
      title: '${v['service'] ?? ''}',
      status: interventionStatus(v),
      children: [
        Text('${v['order_number'] ?? ''} · ${v['customer_name'] ?? ''}'),
        Text('${dateTime(context, _date(v['scheduled_at']))} · ${v['place'] ?? ''}'),
        if (!done) InterventionTasks(itemId: '${v['order_item_id']}', tasks: tasks, onChanged: reload),
        if (v['code_locked'] == true) Text(s.t('iv_locked')),
        if (!done)
          Wrap(
            spacing: 8,
            children: [
              if (phone.isNotEmpty)
                OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse('tel:$phone')), icon: const Icon(Icons.call_outlined), label: Text(s.t('iv_call'))),
              if (v['code_locked'] != true)
                FilledButton(
                  key: Key('iv-proof-${v['order_item_id']}'),
                  onPressed: tasks.every((x) => x['done'] == true)
                      ? () async {
                          final ok = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(builder: (_) => InterventionProofScreen(itemId: '${v['order_item_id']}', title: '${v['service'] ?? ''}')),
                          );
                          if (ok == true) await reload();
                        }
                      : null,
                  child: Text(s.t('iv_finish')),
                ),
            ],
          ),
        if (!done && !tasks.every((x) => x['done'] == true)) Text(s.t('iv_tasksFirst'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class InterventionTasks extends StatelessWidget {
  const InterventionTasks({super.key, required this.itemId, required this.tasks, required this.onChanged});
  final String itemId;
  final List<Map<String, dynamic>> tasks;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, x) in tasks.indexed)
        CheckboxListTile(
          key: Key('iv-task-$itemId-$i'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: x['done'] == true,
          title: Text('${x['label'] ?? ''}'),
          onChanged: (v) async {
            if (await runAction(context, (api) => api.fn('svcCheck', {'order_item_id': itemId, 'index': i, 'done': v == true}))) await onChanged();
          },
        ),
    ],
  );
}

/// Preuve de réalisation. Les fichiers partent sur des emplacements signés avant la validation.
class InterventionProofScreen extends StatefulWidget {
  const InterventionProofScreen({super.key, required this.itemId, required this.title});
  final String itemId;
  final String title;
  @override
  State<InterventionProofScreen> createState() => _InterventionProofScreenState();
}

class _InterventionProofScreenState extends State<InterventionProofScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _report = TextEditingController();
  final _strokes = <List<Offset>>[];
  PickedMedia? _photo;
  Size _pad = const Size(600, 200);

  @override
  void dispose() {
    _code.dispose();
    _report.dispose();
    super.dispose();
  }

  Future<Uint8List> _signature() async {
    final rec = ui.PictureRecorder();
    _InkPainter(_strokes).paint(Canvas(rec), _pad);
    final img = await rec.endRecording().toImage(_pad.width.round(), _pad.height.round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<void> _send() async {
    final s = S.of(context);
    final ok = _form.currentState!.validate();
    if (_strokes.isEmpty || _photo == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t(_strokes.isEmpty ? 'iv_needSign' : 'iv_needPhoto'))));
      return;
    }
    if (!ok) return;
    final png = await _signature();
    if (!mounted) return;
    final done = await runAction(context, (api) async {
      Future<String> put(String kind, PickedMedia m) async {
        final slot = jsonMap(await api.fn('svcProofUpload', {'order_item_id': widget.itemId, 'kind': kind, 'type': m.type, 'size': m.bytes.length}));
        return uploadToSlot(api, slot, m);
      }

      final signature = await put('signatures', PickedMedia(png, 'signature.png', 'image/png'));
      final photo = await put('photos', _photo!);
      await api.fn('svcComplete', {
        'order_item_id': widget.itemId,
        'code': _code.text.trim(),
        'signature': signature,
        'photo': photo,
        'report': _report.text.trim(),
      });
    }, done: s.t('iv_done'));
    if (done && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              key: const Key('iv-code'),
              controller: _code,
              maxLength: 4,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.t('iv_code'), border: const OutlineInputBorder()),
              validator: (v) => RegExp(r'^\d{4}$').hasMatch((v ?? '').trim()) ? null : s.t('iv_code4'),
            ),
            SectionTitle(s.t('iv_sign'), trailing: TextButton(onPressed: () => setState(_strokes.clear), child: Text(s.t('iv_clear')))),
            Semantics(
              label: s.t('iv_sign'),
              child: LayoutBuilder(
                builder: (context, c) {
                  _pad = Size(c.maxWidth, 180);
                  return GestureDetector(
                    key: const Key('iv-pad'),
                    onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                    onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                    child: CustomPaint(size: _pad, painter: _InkPainter(_strokes)),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('iv-photo'),
              onPressed: () async {
                final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/png', 'image/webp'}, maxBytes: 10 * 1024 * 1024);
                if (m != null && mounted) setState(() => _photo = m);
              },
              icon: Icon(_photo == null ? Icons.photo_camera_outlined : Icons.check),
              label: Text(s.t(_photo == null ? 'iv_photo' : 'iv_photoOk')),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('iv-report'),
              controller: _report,
              maxLines: 5,
              maxLength: 4000,
              decoration: InputDecoration(labelText: s.t('iv_report'), border: const OutlineInputBorder()),
              validator: (v) => (v ?? '').trim().length < 10 ? s.t('rs_tooShort', {'n': '10'}) : null,
            ),
            ActionButton(key: const Key('iv-send'), label: s.t('iv_validate'), icon: Icons.verified_outlined, style: ActionStyle.filled, onPressed: _send),
          ],
        ),
      ),
    );
  }
}

/// Signature noire sur fond blanc, lisible une fois exportée.
class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes);
  final List<List<Offset>> strokes;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final ink = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) canvas.drawCircle(s.first, 1.5, ink);
      for (var i = 1; i < s.length; i++) {
        canvas.drawLine(s[i - 1], s[i], ink);
      }
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => true;
}
