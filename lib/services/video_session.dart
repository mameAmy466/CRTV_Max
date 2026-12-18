import 'package:flutter/foundation.dart';

/// Coordination entre le lecteur plein écran et les aperçus vidéo (page Direct,
/// Guide TV).
///
/// Les boîtiers Android TV n'ont souvent qu'un seul décodeur vidéo matériel : si
/// l'aperçu garde le sien (même en pause) pendant que le plein écran démarre, le
/// second lecteur obtient une image VERTE et l'aperçu reste affiché en vignette par
/// dessus. Les aperçus libèrent donc complètement leur lecteur dès qu'un plein écran
/// s'ouvre, et le plein écran attend cette libération avant de créer le sien.
class FullscreenVideo {
  FullscreenVideo._();

  /// Nombre de lecteurs plein écran ouverts (> 0 : les aperçus doivent être libérés).
  static final ValueNotifier<int> active = ValueNotifier<int>(0);

  /// Libération en cours d'un aperçu (le plein écran l'attend avant de démarrer).
  static Future<void>? _releasing;

  static void releasing(Future<void> f) => _releasing = f;

  /// À appeler avant de créer le lecteur plein écran.
  static Future<void> waitForRelease() async {
    final f = _releasing;
    _releasing = null;
    if (f != null) {
      try {
        await f.timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  /// Ouvre un plein écran : signale son ouverture puis sa fermeture.
  static Future<T?> run<T>(Future<T?> Function() push) async {
    active.value++;
    try {
      return await push();
    } finally {
      active.value--;
    }
  }
}
