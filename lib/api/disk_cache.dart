import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Copie persistante des réponses de l'API (dernière version connue).
///
/// Permet un démarrage instantané et un fonctionnement hors-ligne : si le réseau
/// échoue, le client renvoie la dernière réponse enregistrée pour la même URL.
class DiskCache {
  static const _prefix = 'api:';
  static SharedPreferences? _prefs;

  static Future<SharedPreferences?> _p() async {
    try {
      return _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String key, List<int> bytes) async {
    final p = await _p();
    if (p == null) return;
    try {
      await p.setString('$_prefix$key', utf8.decode(bytes));
    } catch (_) {}
  }

  static Future<dynamic> read(String key) async {
    final p = await _p();
    final raw = p?.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    final p = await _p();
    if (p == null) return;
    for (final k in p.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await p.remove(k);
    }
  }
}
