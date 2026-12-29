// Chaîne de paiement (0200, propriétaire 21/12/2026) : même logique que PawapayPayment du site.
//   - pays : seuls ceux allumés par l'administrateur (payOptions) ; liste montrée s'il y en a plusieurs ;
//   - opérateurs : seuls ceux réellement ouverts au paiement dans ce pays ; « Reconnu
//     automatiquement » par défaut ;
//   - numéro : le dernier retenu est pré-rempli ; « Retenir ce numéro » coché par défaut (compte
//     connecté : gardé sur le compte par le serveur ; visiteur : sur cet appareil seulement) ;
//   - position : jointe seulement si la personne coche la case (décochée par défaut).
// Le serveur revérifie pays et opérateur ; cet écran ne fait que proposer.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/tracking.dart';
import '../strings.dart';

const _deviceKey = 'cb_pay_method';
// Le coffre de l'appareil ne bloque jamais un paiement (appareil sans coffre, test).
const _vaultWait = Duration(seconds: 2);

/// Choix du moyen de paiement, partagé entre la caisse et la feuille de paiement.
class PayChoice {
  PayChoice({String initialPhone = ''}) : phone = TextEditingController(text: initialPhone);
  final TextEditingController phone;
  List<Map<String, dynamic>> countries = [];
  String? country;
  String? provider; // null = reconnu automatiquement
  bool remember = true;
  bool geo = false;
  bool signedIn = false;
  bool loaded = false;

  Map<String, dynamic>? get _country {
    for (final c in countries) {
      if (c['code'] == country) return c;
    }
    return null;
  }

  List<Map<String, dynamic>> get providers => [
        for (final p in (_country?['providers'] as List? ?? const [])) Map<String, dynamic>.from(p as Map),
      ];

  /// Nom de l'opérateur tel que le serveur le rend ; repli sur le code.
  String operatorName(String? code) {
    for (final c in countries) {
      for (final p in (c['providers'] as List? ?? const [])) {
        if ((p as Map)['code'] == code) return '${p['name']}';
      }
    }
    return code == 'MOOV_BEN' ? 'Moov Money' : 'MTN MoMo';
  }

  bool get ready => phone.text.replaceAll(RegExp(r'\D'), '').length >= 8;

  Future<void> load(Api api) async {
    try {
      final o = await api.fn('payOptions') as Map;
      countries = [for (final c in (o['countries'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)];
    } catch (_) {
      countries = [];
    }
    country = countries.isEmpty ? 'BEN' : '${countries.first['code']}';
    Map<String, dynamic>? last;
    try {
      final m = await api.fn('payMethodsMine') as Map;
      signedIn = true;
      final list = m['methods'] as List? ?? const [];
      if (list.isNotEmpty) {
        final x = Map<String, dynamic>.from(list.first as Map);
        last = {'country': x['country'], 'provider': x['provider'], 'phone': x['msisdn']};
      }
    } catch (_) {
      signedIn = false;
      try {
        final raw = await const FlutterSecureStorage().read(key: _deviceKey).timeout(_vaultWait);
        if (raw != null) last = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    if (last != null && '${last['phone'] ?? ''}'.isNotEmpty) {
      final l = last;
      if (countries.any((c) => c['code'] == l['country'])) country = '${l['country']}';
      phone.text = '${l['phone']}';
      provider = providers.any((p) => p['code'] == l['provider']) ? '${l['provider']}' : null;
    }
    loaded = true;
  }

  /// Corps de pawapayStart ; la position n'est demandée que si la case est cochée.
  Future<Map<String, dynamic>> startBody(String partnerId) async {
    Map<String, dynamic>? where;
    if (geo) {
      final p = await CourierTracker.currentPosition();
      if (p != null) where = {'lat': p.latitude, 'lng': p.longitude};
    }
    return {
      'partnerId': partnerId,
      'phone': phone.text.trim(),
      'country': ?country,
      'provider': ?provider,
      'remember': signedIn && remember,
      'platform': 'native',
      'geo': ?where,
    };
  }

  /// Après une demande acceptée : le visiteur qui l'a voulu garde le numéro sur l'appareil.
  Future<void> afterStart(String? usedProvider) async {
    if (signedIn) return;
    try {
      const vault = FlutterSecureStorage();
      if (remember) {
        await vault
            .write(
              key: _deviceKey,
              value: jsonEncode({'country': country, 'provider': usedProvider, 'phone': phone.text.trim()}),
            )
            .timeout(_vaultWait);
      } else {
        await vault.delete(key: _deviceKey).timeout(_vaultWait);
      }
    } catch (_) {}
  }

  void dispose() => phone.dispose();
}

/// Champs du moyen de paiement : pays, opérateur, numéro, cases d'accord.
class PayMethodFields extends StatelessWidget {
  const PayMethodFields({super.key, required this.choice, required this.onChanged, this.phoneLabel, this.phoneHelp});
  final PayChoice choice;
  final VoidCallback onChanged;
  final String? phoneLabel;
  final String? phoneHelp;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final en = Localizations.localeOf(context).languageCode == 'en';
    final providers = choice.providers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (choice.countries.length > 1) ...[
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('pm-country'),
            initialValue: choice.country,
            decoration: InputDecoration(labelText: s.t('pay_country')),
            items: [
              for (final c in choice.countries)
                DropdownMenuItem(value: '${c['code']}', child: Text('${en ? c['label_en'] : c['label_fr']}')),
            ],
            onChanged: (v) {
              choice.country = v;
              choice.provider = null;
              onChanged();
            },
          ),
          const SizedBox(height: 8),
        ],
        if (providers.length > 1) ...[
          Text(s.t('pay_operator'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                key: const Key('pm-op-auto'),
                label: Text(s.t('pay_operatorAuto')),
                selected: choice.provider == null,
                onSelected: (_) {
                  choice.provider = null;
                  onChanged();
                },
              ),
              for (final p in providers)
                ChoiceChip(
                  key: Key('pm-op-${p['code']}'),
                  label: Text('${p['name']}'),
                  selected: choice.provider == p['code'],
                  onSelected: (_) {
                    choice.provider = '${p['code']}';
                    onChanged();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        TextField(
          key: const Key('mm-phone'),
          controller: choice.phone,
          keyboardType: TextInputType.phone,
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: phoneLabel ?? s.t('mm_phone'),
            helperText: phoneHelp ?? s.t('mm_phoneHint'),
            helperMaxLines: 3,
          ),
        ),
        CheckboxListTile(
          key: const Key('pm-remember'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: choice.remember,
          title: Text(s.t(choice.signedIn ? 'pay_remember' : 'pay_rememberDevice')),
          onChanged: (v) {
            choice.remember = v ?? false;
            onChanged();
          },
        ),
        CheckboxListTile(
          key: const Key('pm-geo'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: choice.geo,
          title: Text(s.t('pay_geo')),
          subtitle: Text(s.t('pay_geoHelp')),
          onChanged: (v) {
            choice.geo = v ?? false;
            onChanged();
          },
        ),
      ],
    );
  }
}
