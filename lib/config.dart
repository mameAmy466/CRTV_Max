/// Configuration de l'API TVE.
///
/// Surchargeable au build :
///   flutter run --dart-define=TVE_GROUP=lacrtv --dart-define=TVE_BASE_URL=https://tveapi.acan.group/v3
class AppConfig {
  static const String baseUrl = String.fromEnvironment(
    'TVE_BASE_URL',
    defaultValue: 'https://tveapi.acan.group/v3',
  );
  static const String groupCode = String.fromEnvironment(
    'TVE_GROUP',
    defaultValue: 'lacrtv',
  );

  /// Durée de vie du cache mémoire des réponses (les playbacks ne sont jamais mis en cache).
  static const Duration cacheTtl = Duration(seconds: 60);
}
