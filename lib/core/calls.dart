// Appels qui sonnent (propriétaire, 09/12/2026 ; modules flutter_callkit_incoming et
// daily_flutter approuvés). Le serveur envoie un message « données seules » (kind
// incoming_call, src/lib/notify.server.ts) : le téléphone sonne et vibre, écran d'appel en plein
// écran même verrouillé, boutons Répondre / Refuser. Répondre ouvre l'appel vidéo dans
// l'application (/appel/<id>) ; Refuser prévient le serveur (videoCallClose). Mêmes salons Daily
// et mêmes règles que le site (video_call_check : qui peut appeler qui).
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import '../api.dart';

bool get callsSupported {
  if (kIsWeb) return false;
  try {
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
}

final _uuid = RegExp(r'^[0-9a-f-]{36}$');

/// Fait sonner le téléphone pour un appel entrant (application ouverte, en veille ou fermée).
Future<void> showIncomingCall(Map<String, dynamic> data) async {
  final id = '${data['call_id'] ?? ''}';
  if (!_uuid.hasMatch(id)) return;
  final fr = WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';
  final title = '${data['title'] ?? 'CORABEILLE'}'.replaceFirst(
    RegExp(r'^Appel vidéo — '),
    '',
  );
  await FlutterCallkitIncoming.showCallkitIncoming(
    CallKitParams(
      id: id,
      nameCaller: title,
      appName: 'CORABEILLE',
      handle: '${data['body'] ?? ''}',
      type: 1, // appel vidéo
      duration: 45000,
      extra: {'call_id': id},
      missedCallNotification: NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: fr ? 'Appel vidéo manqué' : 'Missed video call',
      ),
      android: AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#0D0D0D',
        actionColor: '#C49A4A',
        textColor: '#FFFFFF',
        incomingCallNotificationChannelName: fr ? 'Appels CORABEILLE' : 'CORABEILLE calls',
        missedCallNotificationChannelName: fr ? 'Appels manqués' : 'Missed calls',
        isShowFullLockedScreen: true,
        isImportant: true,
        textAccept: fr ? 'Répondre' : 'Answer',
        textDecline: fr ? 'Refuser' : 'Decline',
      ),
      ios: const IOSParams(handleType: 'generic', supportsVideo: true),
    ),
  );
}

/// L'appel ne sonne plus (serveur, message « call_cancel », 0.26.0) : quelqu'un a répondu
/// ailleurs, l'appelant a raccroché ou personne n'a répondu. Si l'appelant a raccroché avant la
/// réponse, « Appel manqué » est affiché.
Future<void> cancelIncomingCall(Map<String, dynamic> data) async {
  final id = '${data['call_id'] ?? ''}';
  if (!_uuid.hasMatch(id) || !callsSupported) return;
  try {
    final active = await FlutterCallkitIncoming.activeCalls();
    final ringing = active.any((c) => c.id == id && !c.isAccepted);
    await FlutterCallkitIncoming.endCall(id);
    if (ringing && data['missed'] == '1') {
      final fr = WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'en';
      await FlutterCallkitIncoming.showMissCallNotification(
        CallKitParams(
          id: id,
          nameCaller: 'CORABEILLE',
          appName: 'CORABEILLE',
          type: 1,
          missedCallNotification: NotificationParams(
            showNotification: true,
            isShowCallback: false,
            subtitle: fr ? 'Appel vidéo manqué' : 'Missed video call',
          ),
          android: AndroidParams(
            missedCallNotificationChannelName: fr ? 'Appels manqués' : 'Missed calls',
          ),
        ),
      );
    }
  } catch (e) {
    debugPrint('[appels] arrêt de la sonnerie : $e');
  }
}

/// Réponses aux appels : Répondre → écran d'appel ; Refuser → le serveur est prévenu.
class CallEvents {
  CallEvents(this.api, this.open);
  final Api api;
  final void Function(String route) open;
  StreamSubscription<CallEvent?>? _sub;

  Future<void> start() async {
    if (!callsSupported) return;
    _sub = FlutterCallkitIncoming.onEvent.listen((e) {
      switch (e) {
        case CallEventActionCallAccept(:final callKitParams):
          open('/appel/${callKitParams.id}');
        case CallEventActionCallDecline(:final callKitParams):
          unawaited(
            api.fn('videoCallClose', {'id': callKitParams.id, 'status': 'declined'}).catchError(
              (_) => null,
            ),
          );
        default:
          break;
      }
    });
    // Appel accepté alors que l'application était fermée : on l'ouvre au démarrage.
    try {
      for (final c in await FlutterCallkitIncoming.activeCalls()) {
        if (c.isAccepted && _uuid.hasMatch(c.id)) {
          open('/appel/${c.id}');
          break;
        }
      }
    } catch (_) {}
  }

  void dispose() => _sub?.cancel();
}
