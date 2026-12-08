import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/theme.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/focusable.dart';

/// Ouverture de l'application depuis la carte « En cours de lecture » du téléviseur.
///
/// Android (10 et plus) bloque l'ouverture d'une application qui tourne en arrière-plan,
/// sauf si elle a l'autorisation « Afficher par-dessus les autres applications ».
/// On la propose une fois, au premier lancement de la radio.
class BackgroundOpen {
  static const _channel = MethodChannel('crtv/overlay');
  static const _askedKey = 'overlay_asked_v1';
  static bool _asking = false;

  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> granted() async {
    if (!_android) return true;
    try {
      return await _channel.invokeMethod<bool>('granted') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> openSettings() async {
    try {
      return await _channel.invokeMethod<bool>('request') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Propose l'autorisation (une seule fois) si elle manque.
  static Future<void> askOnce(BuildContext context) async {
    if (!_android || _asking) return;
    _asking = true;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_askedKey) ?? false) return;
      if (await granted()) return;
      await p.setBool(_askedKey, true);
      if (!context.mounted) return;
      await showDialog<void>(context: context, builder: (_) => const _AskDialog());
    } catch (_) {
    } finally {
      _asking = false;
    }
  }
}

class _AskDialog extends StatefulWidget {
  const _AskDialog();

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  bool _noSettings = false;

  Future<void> _allow() async {
    final ok = await BackgroundOpen.openSettings();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _noSettings = true);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: const Color(0xF20B1510),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 900,
          padding: const EdgeInsets.fromLTRB(48, 40, 48, 40),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Rouvrir CRTV depuis le lecteur',
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.w500, color: AppColors.text)),
            const SizedBox(height: 20),
            Text(
              _noSettings
                  ? 'Ce téléviseur n\'ouvre pas ce réglage automatiquement. Allez dans Paramètres › Applications › '
                      'Accès spécial des applications › Afficher par-dessus d\'autres applications, puis activez CRTV.'
                  : 'Pour que le bouton « Ouvrir » de la carte « En cours de lecture » du téléviseur rouvre CRTV '
                      'pendant que la radio joue, autorisez CRTV à « s\'afficher par-dessus les autres applications ».',
              style: const TextStyle(fontSize: 26, height: 1.35, color: AppColors.textMuted),
            ),
            const SizedBox(height: 36),
            FocusTraversalGroup(
              child: RowFocusTrap(
                child: Row(children: [
                  if (!_noSettings) ...[
                    PillButton(label: 'Autoriser', icon: Icons.check_rounded, autofocus: true, onSelect: _allow),
                    const SizedBox(width: 24),
                  ],
                  PillButton(
                    label: _noSettings ? 'OK' : 'Plus tard',
                    autofocus: _noSettings,
                    onSelect: () => Navigator.of(context).pop(),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      );
}
