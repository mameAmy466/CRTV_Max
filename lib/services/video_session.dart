import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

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

  // ------------------------------------------------------------------ Relais
  // Le même lecteur passe de l'aperçu au plein écran (et inversement) : pas de
  // nouveau chargement, la vidéo continue sans coupure.
  static VideoPlayerController? _handoff;
  static String? _handoffKey;

  /// Lecteur actuellement affiché en plein écran (rendu à l'aperçu à la fermeture).
  static VideoPlayerController? _playing;
  static String? _playingKey;

  /// L'aperçu confie son lecteur [c] (chaîne [key]) au plein écran qui s'ouvre.
  static void lend(String key, VideoPlayerController c) {
    _dropHandoff();
    _handoff = c;
    _handoffKey = key;
  }

  /// Reprend le lecteur confié pour la chaîne [key] (null s'il n'y en a pas).
  static VideoPlayerController? take(String key) {
    final c = _handoff;
    if (c == null || _handoffKey != key) return null;
    _handoff = null;
    _handoffKey = null;
    return c;
  }

  static void _dropHandoff() {
    final c = _handoff;
    _handoff = null;
    _handoffKey = null;
    if (c != null) releasing(c.dispose());
  }

  /// Le plein écran déclare le lecteur qu'il affiche (null : aucun).
  static void playing(String? key, VideoPlayerController? c) {
    _playing = c;
    _playingKey = key;
  }

  /// Vrai si [c] appartient encore au plein écran (sinon il a été rendu à l'aperçu).
  static bool ownsPlaying(VideoPlayerController c) => identical(_playing, c);

  /// À appeler avant de créer le lecteur plein écran.
  static Future<void> waitForRelease() async {
    _dropHandoff(); // lecteur confié mais non repris : on libère son décodeur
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
      // À la fermeture, le lecteur du plein écran est rendu à l'aperçu (s'il est là).
      final c = _playing, key = _playingKey;
      _playing = null;
      _playingKey = null;
      if (c != null && key != null) {
        _handoff = c;
        _handoffKey = key;
      }
      active.value--;
      if (c != null) {
        // Personne ne l'a repris (pas d'aperçu de cette chaîne) : on le libère.
        Future.delayed(const Duration(milliseconds: 600), () {
          if (identical(_handoff, c)) _dropHandoff();
        });
      }
    }
  }
}
