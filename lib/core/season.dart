// Décor de saison (serveur 0205, propriétaire 22/12/2026) : le moment du calendrier (fêtes, saisons)
// choisi par le serveur selon le pays et le profil. Rechargé au plus toutes les 30 minutes.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api.dart';

class SeasonTheme {
  const SeasonTheme({
    required this.code,
    required this.accent,
    required this.motif,
    this.accessory = 'none',
    this.frame = 'none',
    this.bannerFr,
    this.bannerEn,
  });
  final String code;
  final Color accent;
  final String motif;

  /// Accessoire posé sur le haut du logo et du bouton d'urgence (chapeau de Noël…).
  final String accessory;
  /// Cadre autour du logo et des photos (couronne de houx).
  final String frame;
  bool get wreath => frame == 'wreath';
  static const accessories = {'santa_hat', 'party_hat', 'flag_ben', 'flower'};
  String? get hatAsset => accessories.contains(accessory) ? 'assets/season/$accessory.png' : null;
  final String? bannerFr;
  final String? bannerEn;

  /// Ornement placé au coin du logo (jamais sur le logo lui-même).
  String get glyph => const {
        'stars': '★',
        'confetti': '✺',
        'honeycomb': '⬢',
        'waves': '≈',
        'flag': '⚑',
        'flowers': '✿',
        'leaves': '❦',
        'drops': '●',
        'sun': '☀',
      }[motif] ??
      '';

  String? banner(String lang) => lang == 'en' ? (bannerEn ?? bannerFr) : (bannerFr ?? bannerEn);

  static SeasonTheme? fromJson(dynamic d) {
    if (d is! Map) return null;
    if (d['enabled'] != true) return null;
    final ev = d['event'];
    final th = d['theme'];
    if (ev is! Map || th is! Map) return null;
    final hex = '${th['accent'] ?? ''}';
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) return null;
    String? txt(dynamic v) => v is String && v.trim().isNotEmpty ? v : null;
    return SeasonTheme(
      code: '${ev['code'] ?? ''}',
      accent: Color(int.parse('FF${hex.substring(1)}', radix: 16)),
      motif: '${th['motif'] ?? 'none'}',
      accessory: '${th['accessory'] ?? 'none'}',
      frame: '${th['frame'] ?? 'none'}',
      bannerFr: txt(th['banner_fr']),
      bannerEn: txt(th['banner_en']),
    );
  }
}

class Season {
  static final notifier = ValueNotifier<SeasonTheme?>(null);
  static final dismissed = <String>{};
  static DateTime? _at;

  static void ensure(Api api) {
    final now = DateTime.now();
    if (_at != null && now.difference(_at!) < const Duration(minutes: 30)) return;
    _at = now;
    unawaited(() async {
      try {
        notifier.value = SeasonTheme.fromJson(await api.fn('seasonTheme'));
      } catch (_) {
        // décor facultatif
      }
    }());
  }
}
