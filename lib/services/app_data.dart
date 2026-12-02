import 'dart:async';

import '../api/tve_api.dart';
import '../models/models.dart';

/// Données chargées au démarrage (splash) et partagées par les écrans.
class AppData {
  static Group? group;
  static List<Channel> channels = const [];

  /// Images à précharger pendant le splash (logos, visuels de l'accueil).
  static final Set<String> imagesToWarm = {};

  /// Logo principal : celui de la chaîne « crtv » si présent, sinon celui du groupe.
  static String? get logo {
    for (final c in channels) {
      if (c.slug == 'crtv' && c.logo != null) return c.logo;
    }
    return group?.logo;
  }

  /// Compatibilité : groupe + chaînes uniquement.
  static Future<void> bootstrap() => preload();

  /// Précharge tout ce qu'affichent les écrans principaux, avec les mêmes requêtes
  /// qu'eux (cache mémoire chaud à l'ouverture) ; chaque réponse est aussi enregistrée
  /// sur la TV par le client API (démarrage hors-ligne).
  ///
  /// [onProgress] reçoit une valeur 0..1. Aucune erreur n'est remontée : un écran
  /// dont la donnée manque la rechargera lui-même.
  static Future<void> preload({void Function(double progress)? onProgress}) async {
    var done = 0;
    late final int total;
    Future<void> step(Future<void> Function() f) async {
      try {
        await f().timeout(const Duration(seconds: 12));
      } catch (_) {}
      done++;
      onProgress?.call(done / total);
    }

    void warm(String? url) {
      if (url != null && url.startsWith('http')) imagesToWarm.add(url);
    }

    final tasks = <Future<void> Function()>[
      // Socle
      () async => group = await api.getGroup(),
      () async {
        channels = await api.channels(includeNow: true);
        for (final c in channels) {
          warm(c.logo);
          warm(c.now?.current?.showPoster);
        }
      },
      // Accueil
      () async => (await api.news(limit: 12)).items.take(4).forEach((n) => warm(n.image)),
      () async => (await api.videos(limit: 15)).items.take(5).forEach((v) => warm(v.thumbnail)),
      () async => (await api.ads(placement: 'web')).forEach((a) => a.assets.take(1).forEach(warm)),
      () async => (await api.shorts(limit: 15)).items.take(6).forEach((s) => warm(s.thumbnail)),
      () => api.externalVideos(feed: 'shorts', limit: 15),
      () async =>
          (await api.videos(category: 'crtv-inside', limit: 15)).items.take(6).forEach((v) => warm(v.thumbnail)),
      () async =>
          (await api.shows(featured: true, kind: 'tv', limit: 20)).items.take(6).forEach((s) => warm(s.portraitImage)),
      // Vidéos
      () => api.categories(has: 'videos'),
      () => api.videos(category: 'journaux-editions', limit: 16),
      () => api.videos(limit: 16),
      // Audios & infos
      () => api.audios(limit: 30),
      () => api.newsCategories(),
      () => api.news(limit: 40),
    ];
    total = tasks.length;
    onProgress?.call(0);
    await Future.wait(tasks.map(step));
  }
}
