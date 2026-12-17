import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/models.dart';
import '../utils/format.dart';
import 'disk_cache.dart';

/// Erreur RFC 9457 (application/problem+json) renvoyée par l'API.
class TveException implements Exception {
  final int status;
  final String code;
  final String title;
  final String? detail;

  const TveException(this.status, this.code, this.title, [this.detail]);

  factory TveException.fromBody(int status, dynamic body) {
    if (body is Map) {
      return TveException(
        (body['status'] as num?)?.toInt() ?? status,
        body['code']?.toString() ?? 'server_error',
        body['title']?.toString() ?? 'Erreur',
        body['detail']?.toString(),
      );
    }
    return TveException(status, 'server_error', 'Erreur HTTP $status');
  }

  /// Message lisible pour l'utilisateur.
  String get userMessage {
    switch (code) {
      case 'playback_unavailable':
        return 'Ce contenu n’est pas disponible à la lecture pour le moment.';
      case 'rate_limited':
        return 'Trop de requêtes. Réessayez dans quelques instants.';
      case 'not_found':
        return 'Contenu introuvable.';
      case 'group_suspended':
        return 'Le service est temporairement suspendu.';
      default:
        return detail ?? title;
    }
  }

  @override
  String toString() => 'TveException($status, $code): ${detail ?? title}';
}

/// Client de l'API TVE v3 pour un groupe donné (par défaut `lacrtv`).
class TveApi {
  TveApi({http.Client? client, String? baseUrl, String? group})
      : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? AppConfig.baseUrl,
        group = group ?? AppConfig.groupCode;

  final http.Client _client;
  final String baseUrl;
  final String group;
  final Map<String, (DateTime, dynamic)> _cache = {};

  Uri _uri(String path, Map<String, Object?> query) {
    final params = <String, String>{};
    query.forEach((k, v) {
      if (v == null) return;
      final s = v is Iterable ? v.join(',') : v.toString();
      if (s.isNotEmpty) params[k] = s;
    });
    return Uri.parse('$baseUrl/groups/$group$path').replace(queryParameters: params.isEmpty ? null : params);
  }

  Future<dynamic> _get(String path, {Map<String, Object?> query = const {}, bool cache = true}) =>
      _getUri(_uri(path, query), cache: cache);

  Future<dynamic> _getUri(Uri uri, {bool cache = true}) async {
    final key = uri.toString();
    if (cache) {
      final hit = _cache[key];
      if (hit != null && DateTime.now().difference(hit.$1) < AppConfig.cacheTtl) return hit.$2;
    }
    try {
      final res =
          await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 20));
      dynamic body;
      try {
        body = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        body = null;
      }
      if (res.statusCode >= 400 || body == null) {
        throw TveException.fromBody(res.statusCode, body);
      }
      if (cache) {
        _cache[key] = (DateTime.now(), body);
        DiskCache.write(key, res.bodyBytes);
      }
      return body;
    } on TveException catch (e) {
      // Erreur métier (404, groupe suspendu…) : on ne masque pas, sauf surcharge serveur.
      if (cache && (e.code == 'rate_limited' || e.status >= 500)) {
        final saved = await DiskCache.read(key);
        if (saved != null) return saved;
      }
      rethrow;
    } catch (_) {
      // Réseau indisponible / délai dépassé : dernière copie enregistrée sur la TV.
      if (cache) {
        final saved = await DiskCache.read(key);
        if (saved != null) {
          _cache[key] = (DateTime.now(), saved);
          return saved;
        }
      }
      rethrow;
    }
  }

  Future<T> _item<T>(String path, T Function(Json) parse,
      {Map<String, Object?> query = const {}, bool cache = true}) async {
    final body = await _get(path, query: query, cache: cache);
    return parse((body['data'] as Map).cast<String, dynamic>());
  }

  Future<Paged<T>> _page<T>(String path, T Function(Json) parse, Map<String, Object?> query) async {
    final body = await _get(path, query: query);
    final data = body['data'];
    final items = data is List ? data.whereType<Map>().map((e) => parse(e.cast<String, dynamic>())).toList() : <T>[];
    final meta = body['meta'];
    return Paged(items, meta is Map ? meta['next_cursor'] as String? : null);
  }

  void clearCache() => _cache.clear();

  // ---------------------------------------------------------------- Groupe
  Future<Group> getGroup() => _item('', Group.fromJson);

  // -------------------------------------------------------------- Chaînes
  Future<List<Channel>> channels({List<String>? kind, bool includeNow = false}) async =>
      (await _page('/channels', Channel.fromJson, {
        'limit': 100,
        'kind': kind,
        'include': includeNow ? 'now' : null,
      }))
          .items;

  Future<Channel> channel(String slug) => _item('/channels/$slug', Channel.fromJson, query: {'include': 'now'});

  /// URL de lecture signée du direct (jamais mise en cache).
  Future<Playback> live(String channelSlug) => _item('/channels/$channelSlug/live', Playback.fromJson, cache: false);

  // ------------------------------------------------------------ Grille TV
  Future<List<ChannelNow>> scheduleNow({List<String>? kind}) async {
    final body = await _get('/schedule/now', query: {'kind': kind}, cache: false);
    return (body['data'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ChannelNow.fromJson(e.cast<String, dynamic>()))
        .whereType<ChannelNow>()
        .toList();
  }

  /// Grille d'une journée (`date` au format YYYY-MM-DD, heure locale du groupe).
  Future<List<ScheduleSlot>> schedule({String? date, String? channel, List<String>? kind}) async {
    final body = await _get('/schedule', query: {'date': date, 'channel': channel, 'kind': kind});
    return (body['data'] as List? ?? const []).map(ScheduleSlot.fromJson).whereType<ScheduleSlot>().toList();
  }

  // ------------------------------------------------------------ Émissions
  Future<Paged<Show>> shows({
    String? channel,
    String? kind,
    String? category,
    bool? featured,
    bool? airing,
    String? q,
    int limit = 20,
    String? cursor,
  }) =>
      _page('/shows', Show.fromJson, {
        'channel': channel,
        'kind': kind,
        'category': category,
        'featured': featured,
        'airing': airing,
        'q': q,
        'limit': limit,
        'cursor': cursor,
      });

  Future<Show> show(String slug) => _item('/shows/$slug', Show.fromJson);

  // -------------------------------------------------------------- Vidéos
  Future<Paged<Video>> videos({
    String? show,
    String? channel,
    String? category,
    bool? featured,
    String? relatedTo,
    String? q,
    int limit = 20,
    String? cursor,
  }) =>
      _page('/videos', Video.fromJson, {
        'show': show,
        'channel': channel,
        'category': category,
        'featured': featured,
        'related_to': relatedTo,
        'q': q,
        'limit': limit,
        'cursor': cursor,
      });

  Future<Playback> videoPlayback(String slug) => _item('/videos/$slug/playback', Playback.fromJson, cache: false);

  // -------------------------------------------------------------- Shorts
  Future<Paged<Short>> shorts({String? channel, int limit = 20, String? cursor}) =>
      _page('/shorts', Short.fromJson, {'channel': channel, 'limit': limit, 'cursor': cursor});

  Future<Playback> shortPlayback(String slug) => _item('/shorts/$slug/playback', Playback.fromJson, cache: false);

  Future<Paged<ExternalVideo>> externalVideos({String? feed, int limit = 20, String? cursor}) =>
      _page('/external-videos', ExternalVideo.fromJson, {'feed': feed, 'limit': limit, 'cursor': cursor});

  // -------------------------------------------------------------- Audios
  /// [origin] : record (émissions enregistrées), upload ou external (podcasts).
  Future<Paged<Audio>> audios({String? show, String? channel, String? origin, int limit = 20, String? cursor}) =>
      _page('/audios', Audio.fromJson,
          {'show': show, 'channel': channel, 'origin': origin, 'limit': limit, 'cursor': cursor});

  // --------------------------------------------------------- Actualités
  // Source : site WordPress de la CRTV (AppConfig.newsBaseUrl), pas l'API TVE.
  // `category` = identifiant WordPress de la catégorie ; `cursor` = numéro de page.

  Uri _wp(String path, Map<String, Object?> query) {
    final params = <String, String>{};
    query.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) params[k] = '$v';
    });
    return Uri.parse('${AppConfig.newsBaseUrl}$path').replace(queryParameters: params);
  }

  Future<Paged<News>> news({String? category, String? search, int limit = 20, String? cursor}) async {
    final page = int.tryParse(cursor ?? '') ?? 1;
    final body = await _getUri(_wp('/posts', {
      'per_page': limit.clamp(1, 100),
      'page': page,
      'categories': category,
      'search': search,
      '_embed': 'wp:featuredmedia,wp:term,author',
    }));
    final items = body is List
        ? body.whereType<Map>().map((e) => newsFromWordPress(e.cast<String, dynamic>())).toList()
        : <News>[];
    return Paged(items, items.length >= limit ? '${page + 1}' : null);
  }

  Future<News> newsItem(String slug) async {
    final body = await _getUri(_wp('/posts', {'slug': slug, '_embed': 'wp:featuredmedia,wp:term,author'}));
    if (body is List && body.isNotEmpty && body.first is Map) {
      return newsFromWordPress((body.first as Map).cast<String, dynamic>());
    }
    throw const TveException(404, 'not_found', 'Article introuvable');
  }

  /// Catégorie WordPress « Promo d'Antenne » (identifiant), si elle existe.
  Future<String?> promoCategory() async {
    final body = await _getUri(_wp('/categories', {'search': 'promo', 'per_page': 20}));
    if (body is! List) return null;
    for (final c in body.whereType<Map>()) {
      final name = htmlToText(c['name']?.toString()).toLowerCase();
      if (name.contains('promo') && ((c['count'] as num?) ?? 0) > 0) return '${c['id']}';
    }
    return null;
  }

  Future<List<NewsCategory>> newsCategories() async {
    final body =
        await _getUri(_wp('/categories', {'per_page': 100, 'orderby': 'count', 'order': 'desc', 'hide_empty': 'true'}));
    if (body is! List) return const [];
    return body
        .whereType<Map>()
        .map((e) => NewsCategory.fromWordPress(e.cast<String, dynamic>()))
        .where((c) =>
            c.name.isNotEmpty &&
            c.postsCount > 0 &&
            c.name.toLowerCase() != 'non classé' &&
            c.name.toLowerCase() != 'uncategorized')
        .toList();
  }

  // ---------------------------------------------------------- Catégories
  Future<List<Category>> categories({String? has}) async =>
      (await _page('/categories', Category.fromJson, {'limit': 100, 'has': has})).items;

  // ---------------------------------------------------------- Publicités
  Future<List<Ad>> ads({String? placement, String? channel}) async =>
      (await _page('/ads', Ad.fromJson, {'placement': placement, 'channel': channel, 'limit': 50})).items;

  // ---------------------------------------------------------- Recherche
  Future<List<SearchHit>> search(String q, {List<String>? types}) async {
    final body = await _get('/search', query: {'q': q, 'types': types});
    return (body['data'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => SearchHit.fromJson(e.cast<String, dynamic>()))
        .whereType<SearchHit>()
        .toList();
  }
}

/// Instance partagée de l'application.
final TveApi api = TveApi();
