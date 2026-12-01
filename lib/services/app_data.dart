import '../api/tve_api.dart';
import '../models/models.dart';

/// Données chargées au démarrage (splash) et partagées par les écrans.
class AppData {
  static Group? group;
  static List<Channel> channels = const [];

  /// Logo principal : celui de la chaîne « crtv » si présent, sinon celui du groupe.
  static String? get logo {
    for (final c in channels) {
      if (c.slug == 'crtv' && c.logo != null) return c.logo;
    }
    return group?.logo;
  }

  static Future<void> bootstrap() async {
    final results = await Future.wait([
      api.getGroup().then<Object?>((g) => g).catchError((_) => null),
      api.channels(includeNow: true).then<Object?>((c) => c).catchError((_) => const <Channel>[]),
    ]);
    group = results[0] as Group?;
    channels = (results[1] as List<Channel>?) ?? const [];
  }
}
