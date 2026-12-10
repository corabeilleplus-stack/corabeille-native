// « J'ai un rucher » (devenir apiculteur reconnu) dans l'application : mêmes fonctions que le
// site. myProfileKind donne l'état ; beekeeperProofUpload un emplacement signé (seau privé
// beekeeper-proofs) pour chaque photo ou document ; beekeeperSubmit envoie la demande avec la
// position du rucher. Seuls les validateurs voient les preuves.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';

/// Position du rucher (remplaçable dans les tests).
Future<Position?> Function()? debugApiaryPosition;

class BeekeeperRequestScreen extends StatefulWidget {
  const BeekeeperRequestScreen({super.key});
  @override
  State<BeekeeperRequestScreen> createState() => _BeekeeperRequestScreenState();
}

class _BeekeeperRequestScreenState extends State<BeekeeperRequestScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  final _name = TextEditingController();
  final _hives = TextEditingController();
  final _photos = <String>[];
  final _docs = <String>[];
  Position? _pos;
  String? _formError;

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
    _name.dispose();
    _hives.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('myProfileKind', {}));
      if (mounted) setState(() => (_d = r, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<Position?> _position() async {
    if (debugApiaryPosition != null) return debugApiaryPosition!();
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p != LocationPermission.always && p != LocationPermission.whileInUse) return null;
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
    );
  }

  Future<void> _locate() async {
    final s = S.of(context);
    setState(() => (_busy = true, _formError = null));
    try {
      final p = await _position();
      if (!mounted) return;
      setState(() => p == null ? _formError = s.t('bk_noGeo') : _pos = p);
    } catch (_) {
      if (mounted) setState(() => _formError = s.t('bk_noGeo'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(String kind) async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context,
        allowed: kind == 'photo'
            ? const {'image/jpeg', 'image/png', 'image/webp'}
            : const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'},
        maxBytes: 10 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => (_busy = true, _formError = null));
    try {
      final t = jsonMap(await api.fn('beekeeperProofUpload', {'kind': kind, 'content_type': m.type}));
      await uploadToSlot(api, {'bucket': 'beekeeper-proofs', 'path': t['path'], 'token': t['token']}, m);
      if (mounted) setState(() => (kind == 'photo' ? _photos : _docs).add('${t['uri']}'));
    } catch (e) {
      if (mounted) setState(() => _formError = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => (_busy = true, _formError = null));
    try {
      await api.fn('beekeeperSubmit', {
        if (_name.text.trim().isNotEmpty) 'apiary_name': _name.text.trim(),
        'hive_count': int.parse(_hives.text.trim()),
        'lat': _pos!.latitude,
        'lng': _pos!.longitude,
        'accuracy': _pos!.accuracy,
        'photos': _photos,
        'documents': _docs,
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('bk_sent'))));
      await _load();
    } catch (e) {
      if (mounted) setState(() => _formError = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final d = _d;
    final bk = jsonMap(d?['beekeeper']);
    final status = '${bk['status'] ?? ''}';
    final hives = int.tryParse(_hives.text.trim()) ?? 0;
    final ready = !_busy && hives >= 1 && _pos != null && _photos.isNotEmpty && _docs.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('bk_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (status == 'verified' || d['kind'] == 'apiculteur')
                      ListTile(leading: const Icon(Icons.verified_outlined), title: Text(s.t('bk_verified')))
                    else if (status == 'pending')
                      ListTile(
                        leading: const Icon(Icons.hourglass_top),
                        title: Text(s.t('bk_pending')),
                        subtitle: Text(bk['visit_confirmed_at'] != null ? s.t('bk_visitDone') : s.t('bk_visitSoon')),
                      )
                    else ...[
                      if (status == 'rejected' || status == 'revoked')
                        ListTile(
                          leading: const Icon(Icons.info_outline),
                          title: Text(s.t(status == 'rejected' ? 'bk_rejected' : 'bk_revoked')),
                          subtitle: '${bk['review_note'] ?? ''}'.isEmpty ? null : Text('${bk['review_note']}'),
                        ),
                      Text(s.t('bk_intro'), style: t.bodyMedium),
                      const SizedBox(height: 12),
                      TextField(controller: _name, maxLength: 200, decoration: InputDecoration(labelText: s.t('bk_name'))),
                      TextField(
                        key: const Key('bk-hives'),
                        controller: _hives,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: s.t('bk_hives')),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('bk-locate'),
                            onPressed: _busy ? null : _locate,
                            icon: const Icon(Icons.my_location),
                            label: Text(_pos == null ? s.t('bk_locate') : s.t('bk_located')),
                          ),
                          OutlinedButton.icon(
                            key: const Key('bk-photo'),
                            onPressed: _busy || _photos.length >= 10 ? null : () => _add('photo'),
                            icon: const Icon(Icons.add_a_photo_outlined),
                            label: Text(s.t('bk_photos', {'n': '${_photos.length}'})),
                          ),
                          OutlinedButton.icon(
                            key: const Key('bk-doc'),
                            onPressed: _busy || _docs.length >= 5 ? null : () => _add('document'),
                            icon: const Icon(Icons.description_outlined),
                            label: Text(s.t('bk_docs', {'n': '${_docs.length}'})),
                          ),
                        ],
                      ),
                      if (_formError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(_formError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        ),
                      const SizedBox(height: 16),
                      FilledButton(key: const Key('bk-submit'), onPressed: ready ? _submit : null, child: Text(s.t('bk_send'))),
                    ],
                  ],
                ),
    );
  }
}
