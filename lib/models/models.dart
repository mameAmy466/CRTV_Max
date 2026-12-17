// Modèles de l'API TVE v3 (https://tveapi.acan.group/v3/docs).
// Le parsing est volontairement tolérant : tout champ absent ou null est accepté.

import '../ui/logos.dart';
import '../utils/format.dart' show htmlToText;

typedef Json = Map<String, dynamic>;

String? _s(dynamic v) => v is String && v.trim().isNotEmpty ? v : null;
int? _i(dynamic v) => v is int ? v : (v is num ? v.toInt() : (v is String ? int.tryParse(v) : null));
DateTime? _d(dynamic v) => v is String ? DateTime.tryParse(v) : null;
Json _m(dynamic v) => v is Map ? v.cast<String, dynamic>() : const {};
List<Json> _l(dynamic v) => v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const [];

/// Référence compacte vers une autre ressource (`name` ou `title`).
class Ref {
  final String slug;
  final String name;
  final String? url;
  final String? logo;
  final String? kind;

  const Ref({required this.slug, required this.name, this.url, this.logo, this.kind});

  static Ref? fromJson(dynamic json) {
    if (json is! Map) return null;
    final j = json.cast<String, dynamic>();
    final slug = _s(j['slug']);
    if (slug == null) return null;
    return Ref(
      slug: slug,
      name: _s(j['name']) ?? _s(j['title']) ?? slug,
      url: _s(j['url']),
      logo: _s(_m(j['images'])['logo']),
      kind: _s(j['kind']),
    );
  }
}

class Paged<T> {
  final List<T> items;
  final String? nextCursor;
  const Paged(this.items, this.nextCursor);
  bool get hasMore => nextCursor != null;
}

class Group {
  final String code;
  final String name;
  final String appName;
  final String? language;
  final String? logo;
  final String? primaryColor;
  final String? about;
  final String? privacyPolicy;
  final String? website;
  final String? email;
  final String? phone;
  final String? version;
  final String? developedBy;
  final Map<String, bool> features;

  const Group({
    required this.code,
    required this.name,
    required this.appName,
    this.language,
    this.logo,
    this.primaryColor,
    this.about,
    this.privacyPolicy,
    this.website,
    this.email,
    this.phone,
    this.version,
    this.developedBy,
    this.features = const {},
  });

  factory Group.fromJson(Json j) {
    final b = _m(j['branding']);
    return Group(
      code: _s(j['code']) ?? '',
      name: _s(j['name']) ?? '',
      appName: _s(b['app_name']) ?? _s(j['name']) ?? 'CRTV',
      language: _s(j['language']),
      logo: _s(b['logo']),
      primaryColor: _s(b['primary_color']),
      about: _s(j['about']),
      privacyPolicy: _s(j['privacy_policy']),
      website: _s(b['website']),
      email: _s(b['email']),
      phone: _s(b['phone']),
      version: _s(b['version']),
      developedBy: _s(b['developed_by']),
      features: _m(j['features']).map((k, v) => MapEntry(k, v == true)),
    );
  }

  bool has(String feature) => features[feature] ?? true;
}

class ScheduleSlot {
  final DateTime startsAt;
  final DateTime endsAt;

  /// Heures telles que renvoyées par l'API (heure locale du groupe), ex. "09:00".
  final String startLabel;
  final String endLabel;
  final bool airing;
  final String showSlug;
  final String showTitle;
  final String? showLogo;
  final String? showPoster;
  final Ref? channel;

  const ScheduleSlot({
    required this.startsAt,
    required this.endsAt,
    required this.startLabel,
    required this.endLabel,
    required this.airing,
    required this.showSlug,
    required this.showTitle,
    this.showLogo,
    this.showPoster,
    this.channel,
  });

  static ScheduleSlot? fromJson(dynamic json) {
    if (json is! Map) return null;
    final j = json.cast<String, dynamic>();
    final starts = _s(j['starts_at']);
    final ends = _s(j['ends_at']);
    if (starts == null || ends == null) return null;
    final show = _m(j['show']);
    final img = _m(show['images']);
    return ScheduleSlot(
      startsAt: DateTime.parse(starts),
      endsAt: DateTime.parse(ends),
      startLabel: _hhmm(starts),
      endLabel: _hhmm(ends),
      airing: j['airing'] == true,
      showSlug: _s(show['slug']) ?? '',
      showTitle: _s(show['title']) ?? '',
      showLogo: _s(img['logo']),
      showPoster: _s(img['poster']) ?? _s(img['logo']),
      channel: Ref.fromJson(j['channel']),
    );
  }

  static String _hhmm(String iso) => iso.length >= 16 ? iso.substring(11, 16) : iso;

  bool isAiringAt(DateTime now) => !now.isBefore(startsAt) && now.isBefore(endsAt);

  /// Progression 0..1 du programme à l'instant [now].
  double progressAt(DateTime now) {
    final total = endsAt.difference(startsAt).inSeconds;
    if (total <= 0) return 0;
    return (now.difference(startsAt).inSeconds / total).clamp(0.0, 1.0);
  }
}

class NowNext {
  final ScheduleSlot? current;
  final ScheduleSlot? next;
  const NowNext(this.current, this.next);

  factory NowNext.fromJson(Json j) => NowNext(ScheduleSlot.fromJson(j['current']), ScheduleSlot.fromJson(j['next']));
}

class Channel {
  final String slug;
  final String name;
  final String kind; // tv, radio, webtv, cinema, acas
  final String? description;
  final String? logo;
  final int order;
  final String? frequency;
  final NowNext? now;

  const Channel({
    required this.slug,
    required this.name,
    required this.kind,
    this.description,
    this.logo,
    this.order = 0,
    this.frequency,
    this.now,
  });

  bool get isRadio => kind == 'radio';

  /// Logo embarqué dans l'app pour cette chaîne (null si aucun).
  String? get assetLogo => Logos.forChannel(slug, name);

  factory Channel.fromJson(Json j) => Channel(
        slug: _s(j['slug']) ?? '',
        name: _s(j['name']) ?? '',
        kind: _s(j['kind']) ?? 'tv',
        description: _s(j['description']),
        logo: _s(_m(j['images'])['logo']),
        order: _i(j['order']) ?? 0,
        frequency: _s(j['frequency']),
        now: j['now'] is Map ? NowNext.fromJson(_m(j['now'])) : null,
      );
}

/// Élément de `/schedule/now` : une ligne par chaîne.
class ChannelNow {
  final Ref channel;
  final NowNext slots;
  const ChannelNow(this.channel, this.slots);

  static ChannelNow? fromJson(Json j) {
    final c = Ref.fromJson(j['channel']);
    if (c == null) return null;
    return ChannelNow(c, NowNext.fromJson(j));
  }
}

class ShowSchedule {
  final List<String> days;
  final String? starts;
  final String? ends;
  const ShowSchedule(this.days, this.starts, this.ends);

  factory ShowSchedule.fromJson(Json j) => ShowSchedule(
        (j['days'] is List ? (j['days'] as List).whereType<String>().toList() : const <String>[]),
        _s(j['starts']),
        _s(j['ends']),
      );
}

class Show {
  final String slug;
  final String title;
  final String? description;
  final String kind; // tv | radio
  final bool featured;
  final String? logo;
  final String? poster;
  final String? portrait;
  final String? landscape;
  final Ref? channel;
  final List<Ref> categories;
  final List<Ref> presenters;
  final List<ShowSchedule> schedules;
  final bool airingNow;

  const Show({
    required this.slug,
    required this.title,
    this.description,
    this.kind = 'tv',
    this.featured = false,
    this.logo,
    this.poster,
    this.portrait,
    this.landscape,
    this.channel,
    this.categories = const [],
    this.presenters = const [],
    this.schedules = const [],
    this.airingNow = false,
  });

  bool get isRadio => kind == 'radio';
  String? get landscapeImage => landscape ?? poster ?? logo;
  String? get portraitImage => portrait ?? poster ?? logo;

  factory Show.fromJson(Json j) {
    final img = _m(j['images']);
    return Show(
      slug: _s(j['slug']) ?? '',
      title: _s(j['title']) ?? '',
      description: _s(j['description']),
      kind: _s(j['kind']) ?? 'tv',
      featured: j['featured'] == true,
      logo: _s(img['logo']),
      poster: _s(img['poster']),
      portrait: _s(img['portrait']),
      landscape: _s(img['landscape']),
      channel: Ref.fromJson(j['channel']),
      categories: _l(j['categories']).map(Ref.fromJson).whereType<Ref>().toList(),
      presenters: _l(j['presenters']).map(Ref.fromJson).whereType<Ref>().toList(),
      schedules: _l(j['schedules']).map(ShowSchedule.fromJson).toList(),
      airingNow: j['airing_now'] == true,
    );
  }
}

class Video {
  final String slug;
  final String title;
  final String? description;
  final int? duration; // secondes
  final DateTime? publishedAt;
  final String source; // vod | youtube | dailymotion
  final String? externalId;
  final String? thumbnail;
  final Ref? show;
  final Ref? channel;

  const Video({
    required this.slug,
    required this.title,
    this.description,
    this.duration,
    this.publishedAt,
    this.source = 'vod',
    this.externalId,
    this.thumbnail,
    this.show,
    this.channel,
  });

  factory Video.fromJson(Json j) => Video(
        slug: _s(j['slug']) ?? '',
        title: _s(j['title']) ?? '',
        description: _s(j['description']),
        duration: _i(j['duration']),
        publishedAt: _d(j['published_at']),
        source: _s(j['source']) ?? 'vod',
        externalId: _s(j['external_id']),
        thumbnail: _s(_m(j['images'])['thumbnail']),
        show: Ref.fromJson(j['show']),
        channel: Ref.fromJson(j['channel']),
      );
}

class Short {
  final String slug;
  final String title;
  final String? description;
  final int? duration;
  final DateTime? publishedAt;
  final String? thumbnail;
  final Ref? show;
  final Ref? channel;
  final Ref? video;

  const Short({
    required this.slug,
    required this.title,
    this.description,
    this.duration,
    this.publishedAt,
    this.thumbnail,
    this.show,
    this.channel,
    this.video,
  });

  factory Short.fromJson(Json j) => Short(
        slug: _s(j['slug']) ?? '',
        title: _s(j['title']) ?? '',
        description: _s(j['description']),
        duration: _i(j['duration']),
        publishedAt: _d(j['published_at']),
        thumbnail: _s(_m(j['images'])['thumbnail']),
        show: Ref.fromJson(j['show']),
        channel: Ref.fromJson(j['channel']),
        video: Ref.fromJson(j['video']),
      );
}

class ExternalVideo {
  final String id;
  final String provider;
  final String externalId;
  final String title;
  final int? duration;
  final DateTime? publishedAt;
  final String? thumbnail;
  final String? watchUrl;

  const ExternalVideo({
    required this.id,
    required this.provider,
    required this.externalId,
    required this.title,
    this.duration,
    this.publishedAt,
    this.thumbnail,
    this.watchUrl,
  });

  factory ExternalVideo.fromJson(Json j) => ExternalVideo(
        id: _s(j['id']) ?? '',
        provider: _s(j['provider']) ?? 'youtube',
        externalId: _s(j['external_id']) ?? '',
        title: _s(j['title']) ?? '',
        duration: _i(j['duration']),
        publishedAt: _d(j['published_at']),
        thumbnail: _s(_m(j['images'])['thumbnail']),
        watchUrl: _s(j['watch_url']),
      );
}

class Audio {
  final String slug;
  final String title;
  final String? description;
  final DateTime? publishedAt;
  final String? mediaUrl;
  final String? thumbnail;
  final Ref? show;
  final Ref? channel;

  const Audio({
    required this.slug,
    required this.title,
    this.description,
    this.publishedAt,
    this.mediaUrl,
    this.thumbnail,
    this.show,
    this.channel,
  });

  factory Audio.fromJson(Json j) => Audio(
        slug: _s(j['slug']) ?? '',
        title: _s(j['title']) ?? '',
        description: _s(j['description']),
        publishedAt: _d(j['published_at']),
        mediaUrl: _s(j['media_url']),
        thumbnail: _s(_m(j['images'])['thumbnail']),
        show: Ref.fromJson(j['show']),
        channel: Ref.fromJson(j['channel']),
      );
}

class News {
  final String slug;
  final String title;
  final String? excerpt;
  final String? content; // HTML (endpoint item uniquement)
  final DateTime? publishedAt;
  final String? image;
  final List<Ref> categories;
  final String? author;

  const News({
    required this.slug,
    required this.title,
    this.excerpt,
    this.content,
    this.publishedAt,
    this.image,
    this.categories = const [],
    this.author,
  });

  factory News.fromJson(Json j) => News(
        slug: _s(j['slug']) ?? '',
        title: _s(j['title']) ?? '',
        excerpt: _s(j['excerpt']),
        content: _s(j['content']),
        publishedAt: _d(j['published_at']),
        image: _s(_m(j['images'])['featured']),
        categories: _l(j['categories']).map(Ref.fromJson).whereType<Ref>().toList(),
      );
}

/// Article du site d'actualités de la CRTV (WordPress, `wp/v2/posts?_embed`).
News newsFromWordPress(Json j) {
  final embedded = _m(j['_embedded']);
  // Image à la une : taille moyenne/grande de préférence (plus légère que l'original).
  String? image;
  final media = _l(embedded['wp:featuredmedia']);
  if (media.isNotEmpty) {
    final sizes = _m(_m(media.first['media_details'])['sizes']);
    for (final k in const ['medium_large', 'large', 'full']) {
      image ??= _s(_m(sizes[k])['source_url']);
    }
    image ??= _s(media.first['source_url']);
  }
  image ??= _s(j['jetpack_featured_media_url']);
  final og = _l(_m(j['yoast_head_json'])['og_image']);
  if (og.isNotEmpty) image ??= _s(og.first['url']);

  final categories = <Ref>[];
  final terms = embedded['wp:term'];
  if (terms is List) {
    for (final group in terms) {
      for (final t in _l(group)) {
        if (t['taxonomy'] != 'category') continue;
        final name = htmlToText(_s(t['name']));
        if (name.isEmpty || _s(t['slug']) == 'uncategorized' || _s(t['slug']) == 'non-classe') continue;
        categories.add(Ref(slug: '${t['id']}', name: name));
      }
    }
  }

  final dateGmt = _s(j['date_gmt']);
  final excerpt =
      htmlToText(_s(_m(j['excerpt'])['rendered'])).replaceAll(RegExp(r'\s*\[(…|&hellip;|\.\.\.)\]\s*$'), '…');
  return News(
    slug: _s(j['slug']) ?? '${j['id']}',
    title: htmlToText(_s(_m(j['title'])['rendered'])),
    excerpt: excerpt.isEmpty ? null : excerpt,
    content: _s(_m(j['content'])['rendered']),
    publishedAt: dateGmt != null ? DateTime.tryParse('${dateGmt}Z') : _d(j['date']),
    image: image,
    categories: categories,
    author: () {
      final a = _l(embedded['author']);
      final name = a.isNotEmpty ? htmlToText(_s(a.first['name'])) : '';
      return name.isEmpty ? null : name;
    }(),
  );
}

class NewsCategory {
  final String slug;
  final String name;
  final int postsCount;
  const NewsCategory(this.slug, this.name, this.postsCount);

  factory NewsCategory.fromJson(Json j) =>
      NewsCategory(_s(j['slug']) ?? '', _s(j['name']) ?? '', _i(j['posts_count']) ?? 0);

  /// Catégorie WordPress : l'identifiant numérique sert de clé de filtre.
  factory NewsCategory.fromWordPress(Json j) =>
      NewsCategory('${j['id']}', htmlToText(_s(j['name'])), _i(j['count']) ?? 0);
}

class Category {
  final String slug;
  final String name;
  final String? logo;
  final int? order;
  const Category(this.slug, this.name, this.logo, this.order);

  factory Category.fromJson(Json j) =>
      Category(_s(j['slug']) ?? '', _s(j['name']) ?? '', _s(_m(j['images'])['logo']), _i(j['order']));
}

class Ad {
  final String slug;
  final String name;
  final String placement; // web | live | replays | shorts
  final String format; // image | video | audio | html
  final List<String> assets;
  final String? clickUrl;
  final Ref? channel;

  const Ad({
    required this.slug,
    required this.name,
    required this.placement,
    required this.format,
    this.assets = const [],
    this.clickUrl,
    this.channel,
  });

  factory Ad.fromJson(Json j) => Ad(
        slug: _s(j['slug']) ?? '',
        name: _s(j['name']) ?? '',
        placement: _s(j['placement']) ?? 'web',
        format: _s(j['format']) ?? 'image',
        assets: j['assets'] is List ? (j['assets'] as List).whereType<String>().toList() : const [],
        clickUrl: _s(j['click_url']),
        channel: Ref.fromJson(j['channel']),
      );
}

/// Descripteur de lecture (jamais mis en cache ; URL signée qui expire).
class Playback {
  final String protocol; // hls | audio | youtube | dailymotion
  final String url;
  final DateTime? expiresAt;

  const Playback({required this.protocol, required this.url, this.expiresAt});

  bool get isNativelyPlayable => protocol == 'hls' || protocol == 'audio' || protocol == 'mp4';

  factory Playback.fromJson(Json j) {
    final urls = _m(j['urls']);
    return Playback(
      protocol: _s(j['protocol']) ?? 'hls',
      url: _s(urls['android']) ?? _s(urls['default']) ?? _s(urls['web']) ?? '',
      expiresAt: _d(j['expires_at']),
    );
  }
}

/// Résultat de `/search` : une émission, vidéo, audio ou actualité.
class SearchHit {
  final String type;
  final Object item; // Show | Video | Audio | News
  const SearchHit(this.type, this.item);

  static SearchHit? fromJson(Json j) {
    switch (j['type']) {
      case 'show':
        return SearchHit('show', Show.fromJson(j));
      case 'video':
        return SearchHit('video', Video.fromJson(j));
      case 'audio':
        return SearchHit('audio', Audio.fromJson(j));
      case 'news':
        return SearchHit('news', News.fromJson(j));
    }
    return null;
  }
}
