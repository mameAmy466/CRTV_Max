import 'package:flutter/material.dart';

import '../api/tve_api.dart';
import '../models/models.dart';
import '../services/app_data.dart';
import 'screens/detail_screens.dart';
import 'screens/live_player_screen.dart';
import 'screens/player_screen.dart';

/// Actions de navigation communes à tous les écrans.
class Go {
  static Future<void> channel(BuildContext context, Channel ch, {String backLabel = 'Retour'}) =>
      LivePlayerScreen.open(context, ch, backLabel: backLabel);

  /// Direct à partir d'une case de grille (Guide TV) ou d'une émission.
  static Future<void> channelSlug(
    BuildContext context,
    String slug, {
    String? title,
    String? channelName,
    String? subtitle,
    String? artwork,
    bool radio = false,
    String backLabel = 'Retour',
  }) {
    final known = AppData.channels.where((c) => c.slug == slug);
    final ch = known.isNotEmpty
        ? known.first
        : Channel(slug: slug, name: channelName ?? title ?? slug, kind: radio ? 'radio' : 'tv');
    return LivePlayerScreen.open(context, ch, backLabel: backLabel);
  }

  static Future<void> video(BuildContext context, Video v, {int? startAt}) => PlayerScreen.open(
        context,
        PlayRequest(
          title: v.title,
          kicker: [v.channel?.name, v.show?.name].whereType<String>().join(' / '),
          artwork: v.thumbnail,
          startAt: startAt,
          resumeVideo: v,
          resolve: () => api.videoPlayback(v.slug),
        ),
      );

  static Future<void> short(BuildContext context, Short s) => PlayerScreen.open(
        context,
        PlayRequest(
          title: s.title,
          kicker: s.channel?.name,
          artwork: s.thumbnail,
          resolve: () => api.shortPlayback(s.slug),
        ),
      );

  static Future<void> audio(BuildContext context, Audio a) => PlayerScreen.open(
        context,
        PlayRequest(
          title: a.title,
          kicker: [a.channel?.name, a.show?.name].whereType<String>().join(' / '),
          artwork: a.thumbnail,
          audioOnly: true,
          resolve: () async {
            if (a.mediaUrl == null) {
              throw const TveException(404, 'playback_unavailable', 'Indisponible');
            }
            return Playback(protocol: 'audio', url: a.mediaUrl!);
          },
        ),
      );

  static Future<void> show(BuildContext context, String slug, {Show? preview, bool promo = false}) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ShowScreen(slug: slug, preview: preview, promo: promo)));

  static Future<void> news(BuildContext context, News n) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => NewsScreen(news: n)));
}
