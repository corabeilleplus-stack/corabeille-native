// Diffuser un direct avec la caméra et le micro de l'appareil (téléphone, tablette).
//
// Règle du site (0031) : l'envoi WebRTC est exclu (Cloudflare ne l'enregistre pas et ne le
// relaie pas vers les réseaux) ; l'application envoie donc en RTMPS, comme OBS ou Larix, vers
// l'entrée du direct (`studioIngest`), et Cloudflare enregistre et relaie.
//
// Deux moteurs, choisis selon l'appareil (propriétaire, 10/12/2026 : « compatible et adapté à
// n'importe quel appareil ») : HaishinKit (Android, iPhone, Mac) d'abord, api.video (Android,
// iPhone) si le premier ne démarre pas. Aucun écran n'appelle un moteur directement : tout passe
// par [LivePublisher].
import 'dart:async';
import 'dart:io' show Platform;

import 'package:apivideo_live_stream/apivideo_live_stream.dart' as av;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart';
import 'package:haishin_kit/haishin_kit.dart' as hk;

enum LiveState { idle, preparing, ready, connecting, live, error }

/// Qualité d'envoi (mêmes paliers que les réglages OBS du site).
class LiveQuality {
  const LiveQuality(this.width, this.height, this.fps, this.videoKbps, this.audioKbps);
  final int width;
  final int height;
  final int fps;
  final int videoKbps;
  final int audioKbps;

  static const economy = LiveQuality(854, 480, 30, 1000, 96);
  static const mobile = LiveQuality(1280, 720, 30, 2500, 128);
  static const standard = LiveQuality(1920, 1080, 30, 4500, 128);

  /// Un téléphone n'envoie jamais plus que « standard » (le palier « hd » 60 i/s est pour OBS).
  static LiveQuality of(String profile) => switch (profile) {
        'economy' => economy,
        'standard' || 'hd' => standard,
        _ => mobile,
      };
}

/// Adresse RTMPS complète : serveur + clé (la clé n'est jamais affichée).
String rtmpsTarget(String server, String key) {
  final s = server.trim();
  final k = key.trim();
  if (s.isEmpty || k.isEmpty) return '';
  return s.endsWith('/') ? '$s$k' : '$s/$k';
}

abstract class LivePublisher {
  final state = ValueNotifier<LiveState>(LiveState.idle);
  final error = ValueNotifier<String?>(null);
  final muted = ValueNotifier<bool>(false);

  /// Nom du moteur (pour le journal et l'aide).
  String get engine;

  /// Prépare la caméra et le micro vers l'entrée du direct (serveur + clé, jamais affichés).
  Future<void> prepare(LiveQuality quality, String server, String key);

  /// Aperçu de la caméra.
  Widget preview();

  /// Se connecte : le direct démarre.
  Future<void> start();
  Future<void> stop();
  Future<void> switchCamera();
  Future<void> setMuted(bool value);
  Future<void> dispose();

  static LivePublisher Function()? _factory;

  /// Essais : moteur simulé.
  @visibleForTesting
  static set debugFactory(LivePublisher Function()? f) => _factory = f;

  /// Moteurs disponibles sur cet appareil, dans l'ordre d'essai.
  static List<LivePublisher Function()> engines() {
    final f = _factory;
    if (f != null) return [f];
    if (kIsWeb) return const [];
    return [
      if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) HaishinPublisher.new,
      if (Platform.isAndroid || Platform.isIOS) ApiVideoPublisher.new,
    ];
  }

  /// Le premier moteur qui démarre ; null si aucun ne fonctionne sur cet appareil.
  static Future<LivePublisher?> open(LiveQuality quality, String server, String key) async {
    for (final make in engines()) {
      LivePublisher? p;
      try {
        p = make();
        await p.prepare(quality, server, key);
        return p;
      } catch (_) {
        await p?.dispose();
      }
    }
    return null;
  }
}

/// Moteur HaishinKit (RTMPS et SRT).
class HaishinPublisher extends LivePublisher {
  hk.MediaMixer? _mixer;
  hk.StreamSession? _session;
  List<hk.VideoSource> _sources = const [];
  int _camera = 0;
  LiveQuality _quality = LiveQuality.mobile;
  StreamSubscription<hk.StreamSessionReadyState>? _sub;
  String _url = '';

  @override
  String get engine => 'HaishinKit';

  @override
  Future<void> prepare(LiveQuality quality, String server, String key) async {
    state.value = LiveState.preparing;
    _quality = quality;
    _url = rtmpsTarget(server, key);
    if (_url.isEmpty) throw StateError('ingest');
    _sources = await hk.HaishinKitPlatformInterface.instance.videoSources;
    if (_sources.isEmpty) throw StateError('camera');
    // Caméra arrière d'abord (on filme le rucher), avant si l'appareil n'en a pas.
    final back = _sources.indexWhere((s) => s.position == hk.CameraPosition.back);
    _camera = back < 0 ? 0 : back;
    final mixer = await hk.MediaMixer.create();
    _mixer = mixer;
    await mixer.attachAudio(0, hk.AudioSource());
    await mixer.attachVideo(0, _sources[_camera]);
    await mixer.startRunning();
    _session = await _newSession(_url);
    state.value = LiveState.ready;
  }

  Future<hk.StreamSession> _newSession(String url) async {
    final s = await hk.StreamSession.create(url, hk.StreamSessionMode.publish);
    s.videoSettings = hk.VideoCodecSettings(
      width: _quality.width,
      height: _quality.height,
      bitrate: _quality.videoKbps * 1000,
      frameInterval: 2,
      profileLevel: hk.ProfileLevel.h264High40,
    );
    await _sub?.cancel();
    _sub = s.readyState.listen((r) {
      state.value = switch (r) {
        hk.StreamSessionReadyState.open => LiveState.live,
        hk.StreamSessionReadyState.connecting => LiveState.connecting,
        _ => state.value == LiveState.live ? LiveState.ready : state.value,
      };
    });
    return s;
  }

  @override
  Widget preview() {
    final s = _session;
    return s == null ? const SizedBox.expand() : hk.StreamSessionViewTexture(s);
  }

  @override
  Future<void> start() async {
    state.value = LiveState.connecting;
    error.value = null;
    try {
      final s = _session ?? await _newSession(_url);
      _session = s;
      await s.connect();
    } catch (e) {
      state.value = LiveState.error;
      error.value = e is hk.StreamSessionException ? e.message : '$e';
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _session?.close();
    } catch (_) {}
    state.value = LiveState.ready;
  }

  @override
  Future<void> switchCamera() async {
    if (_sources.length < 2) return;
    _camera = (_camera + 1) % _sources.length;
    await _mixer?.attachVideo(0, _sources[_camera]);
  }

  @override
  Future<void> setMuted(bool value) async {
    final m = _mixer;
    if (m == null) return;
    m.audioMixerSettings = m.audioMixerSettings.copyWith(isMuted: value);
    muted.value = value;
  }

  @override
  Future<void> dispose() async {
    await _sub?.cancel();
    try {
      await _session?.close();
      await _session?.dispose();
    } catch (_) {}
    try {
      await _mixer?.dispose();
    } catch (_) {}
    _session = null;
    _mixer = null;
    state.value = LiveState.idle;
  }
}

/// Moteur api.video (RTMP/RTMPS, Android et iPhone).
class ApiVideoPublisher extends LivePublisher {
  av.ApiVideoLiveStreamController? _c;
  String _server = '';
  String _key = '';

  @override
  String get engine => 'api.video';

  @override
  Future<void> prepare(LiveQuality quality, String server, String key) async {
    if (server.trim().isEmpty || key.trim().isEmpty) throw StateError('ingest');
    _server = server.trim().endsWith('/') ? server.trim() : '${server.trim()}/';
    _key = key.trim();
    state.value = LiveState.preparing;
    final res = switch (quality.height) {
      <= 480 => av.Resolution.RESOLUTION_480,
      <= 720 => av.Resolution.RESOLUTION_720,
      _ => av.Resolution.RESOLUTION_1080,
    };
    final c = av.ApiVideoLiveStreamController(
      initialAudioConfig: av.AudioConfig(bitrate: quality.audioKbps * 1000),
      initialVideoConfig: av.VideoConfig(bitrate: quality.videoKbps * 1000, resolution: res, fps: quality.fps),
      initialCameraPosition: av.CameraPosition.back,
      onConnectionSuccess: () => state.value = LiveState.live,
      onConnectionFailed: (e) {
        state.value = LiveState.error;
        error.value = e;
      },
      onDisconnection: () {
        if (state.value == LiveState.live) state.value = LiveState.ready;
      },
      onError: (e) => error.value = '$e',
    );
    _c = c;
    await c.initialize();
    state.value = LiveState.ready;
  }

  @override
  Widget preview() {
    final c = _c;
    return c == null ? const SizedBox.expand() : av.ApiVideoCameraPreview(controller: c);
  }

  @override
  Future<void> start() async {
    final c = _c;
    if (c == null) throw StateError('ingest');
    state.value = LiveState.connecting;
    error.value = null;
    await c.startStreaming(streamKey: _key, url: _server);
  }

  @override
  Future<void> stop() async {
    try {
      await _c?.stopStreaming();
    } catch (_) {}
    state.value = LiveState.ready;
  }

  @override
  Future<void> switchCamera() async => _c?.switchCamera();

  @override
  Future<void> setMuted(bool value) async {
    await _c?.setIsMuted(value);
    muted.value = value;
  }

  @override
  Future<void> dispose() async {
    try {
      await _c?.dispose();
    } catch (_) {}
    _c = null;
    state.value = LiveState.idle;
  }
}
