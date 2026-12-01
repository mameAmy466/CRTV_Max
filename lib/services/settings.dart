import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Préférences locales de l'utilisateur.
class AppSettings {
  AppSettings._();
  static final instance = AppSettings._();

  /// Lance automatiquement l'aperçu du direct dans « Les directs ».
  final autoplay = ValueNotifier<bool>(true);

  /// Propose de reprendre une vidéo là où elle a été arrêtée.
  final resume = ValueNotifier<bool>(true);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      autoplay.value = p.getBool('autoplay') ?? true;
      resume.value = p.getBool('resume') ?? true;
    } catch (_) {}
  }

  Future<void> set(String key, bool value) async {
    (key == 'autoplay' ? autoplay : resume).value = value;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(key, value);
    } catch (_) {}
  }

  Future<void> clearHistory() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('resume_v1');
    } catch (_) {}
  }
}
