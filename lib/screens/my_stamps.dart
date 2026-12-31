// « Mes tampons et signatures » (0246) : comme sur le site, chacun dépose l'image scannée (PNG) de sa signature
// (responsables, rôle d'équipe vérifié par le serveur) ou de son tampon de membre, privé ou public. Le serveur vérifie
// l'image et la range dans le seau privé ; elle n'est posée que sur les documents que les règles désignent.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

/// 3 Mo d'image au plus, comme le serveur.
const stampMaxBytes = 3 * 1024 * 1024;

/// Vrai si les octets commencent par la signature PNG.
bool isPng(Uint8List b) =>
    b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47 && b[4] == 0x0d && b[5] == 0x0a;

class MyStampsScreen extends StatefulWidget {
  const MyStampsScreen({super.key});
  @override
  State<MyStampsScreen> createState() => _MyStampsScreenState();
}

class _MyStampsScreenState extends State<MyStampsScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  String _kind = 'member';
  bool _public = false;
  final _label = TextEditingController();
  final _title = TextEditingController();
  final _width = TextEditingController(text: '40');
  Uint8List? _png;
  String? _name;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _label.dispose();
    _title.dispose();
    _width.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('stampMine', {}));
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pick() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['png']);
      if (files.isEmpty) return;
      final bytes = await files.first.readAsBytes();
      if (!isPng(bytes) || bytes.length > stampMaxBytes) {
        messenger.showSnackBar(SnackBar(content: Text(s.t('stp_badFile'))));
        return;
      }
      setState(() => (_png = bytes, _name = files.first.name));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('stp_error'))));
    }
  }

  bool get _valid {
    final mm = int.tryParse(_width.text.trim()) ?? 0;
    return _png != null &&
        _label.text.trim().length >= 2 &&
        mm >= 10 &&
        mm <= 120 &&
        (_kind != 'signature' || _title.text.trim().length >= 2);
  }

  Future<void> _upload() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('stampUpload', {
        'kind': _kind,
        'label': _label.text.trim(),
        'signerTitle': _kind == 'signature' ? _title.text.trim() : null,
        'usage': _kind == 'member' && _public ? 'public' : (_kind == 'member' ? 'private' : 'public'),
        'printWidthMm': int.parse(_width.text.trim()),
        'png': base64Encode(_png!),
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('stp_uploaded'))));
      setState(() => (_png = null, _name = null));
      _label.clear();
      _title.clear();
      await _load();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('stp_error'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive(String id) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).api.fn('stampArchive', {'id': id});
      messenger.showSnackBar(SnackBar(content: Text(s.t('stp_archived'))));
      await _load();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('stp_error'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    Widget body;
    if (d == null) {
      body = _error != null ? ErrorState(_error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    } else {
      final stamps = jsonList(d['stamps']);
      final canSign = d['canSign'] == true;
      final kinds = [if (canSign) 'signature', 'member'];
      if (!kinds.contains(_kind)) _kind = kinds.first;
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(s.t('stp_intro'), style: t.bodyMedium),
          const SizedBox(height: 12),
          if (stamps.isEmpty) Text(s.t('stp_none'), key: const Key('stp-none'), style: t.bodySmall),
          for (final st in stamps.map(jsonMap))
            Card(
              child: ListTile(
                key: Key('stp-${st['id']}'),
                leading: const Icon(Icons.approval_outlined),
                title: Text('${st['label'] ?? ''}'),
                subtitle: Text(s.t('stp_kind_${st['kind']}')),
                trailing: TextButton(onPressed: () => _archive('${st['id']}'), child: Text(s.t('stp_archive'))),
              ),
            ),
          const SizedBox(height: 16),
          if (kinds.length > 1)
            SegmentedButton<String>(
              key: const Key('stp-kind'),
              segments: [for (final k in kinds) ButtonSegment(value: k, label: Text(s.t('stp_kind_$k')))],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _label,
            maxLength: 80,
            decoration: InputDecoration(labelText: s.t('stp_label')),
            onChanged: (_) => setState(() {}),
          ),
          if (_kind == 'signature')
            TextField(
              controller: _title,
              maxLength: 80,
              decoration: InputDecoration(labelText: s.t('stp_signerTitle')),
              onChanged: (_) => setState(() {}),
            ),
          if (_kind == 'member')
            SwitchListTile(
              key: const Key('stp-public'),
              contentPadding: EdgeInsets.zero,
              value: _public,
              title: Text(s.t(_public ? 'stp_public' : 'stp_private')),
              onChanged: (v) => setState(() => _public = v),
            ),
          TextField(
            controller: _width,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('stp_width')),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('stp-pick'),
            onPressed: _pick,
            icon: const Icon(Icons.image_outlined),
            label: Text(_name == null ? s.t('stp_pick') : s.t('stp_picked', {'name': _name!})),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('stp-upload'),
            onPressed: _valid && !_busy ? _upload : null,
            child: Text(s.t('stp_upload')),
          ),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('stp_title'))), body: body);
  }
}
