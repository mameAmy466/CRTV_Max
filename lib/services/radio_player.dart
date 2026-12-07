import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../api/tve_api.dart';
import '../models/models.dart';
import '../ui/logos.dart';
import '../utils/format.dart';

/// Piste audio : épisode de replay radio ou direct d'une station.
class RadioTrack {
  const RadioTrack({
    required this.id,
    required this.title,
    required this.channelName,
    required this.resolve,
    this.subtitle,
    this.artwork,
    this.logo,
    this.assetLogo,
    this.live = false,
  });

  final String id;
  final String title;
  final String channelName;
  final String? subtitle;
  final String? artwork;
  final String? logo;
  final String? assetLogo;
  final bool live;
  final Future<Playback> Function() resolve;

  factory RadioTrack.audio(Audio a, Channel? ch) => RadioTrack(
        id: 'a:${a.slug}',
        title: a.title,
        channelName: a.channel?.name ?? '',
        subtitle: [a.show?.name, frenchDate(a.publishedAt)].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        artwork: a.thumbnail,
        logo: ch?.logo,
        assetLogo: Logos.forChannel(a.channel?.slug, a.channel?.name),
        resolve: () async {
          if (a.mediaUrl == null) throw const TveException(404, 'playback_unavailable', 'Indisponible');
          return Playback(protocol: 'audio', url: a.mediaUrl!);
        },
      );

  factory RadioTrack.live(Channel c) => RadioTrack(
        id: 'l:${c.slug}',
        title: c.now?.current?.showTitle ?? 'En direct',
        channelName: c.name,
        subtitle: [
          if (c.now?.current != null) '${c.now!.current!.startLabel} – ${c.now!.current!.endLabel}',
          if (c.frequency != null) c.frequency!,
          'Direct',
        ].join(' · '),
        artwork: c.now?.current?.showPoster,
        logo: c.logo,
        assetLogo: c.assetLogo,
        live: true,
        resolve: () => api.live(c.slug),
      );
}

/// Lecteur radio global : la lecture continue quand on change d'onglet ou d'écran,
/// et la mini-barre du bas permet de la contrôler depuis toute l'application.
class RadioPlayer extends ChangeNotifier {
  RadioPlayer._();
  static final RadioPlayer instance = RadioPlayer._();

  RadioTrack? _track;
  VideoPlayerController? _ctrl;
  bool _loading = false;
  String? _error;
  int _session = 0;

  RadioTrack? get track => _track;
  bool get loading => _loading;
  String? get error => _error;
  bool get playing => _ctrl?.value.isPlaying ?? false;

  /// Vrai quand une piste est chargée (en lecture ou en pause) : la mini-barre s'affiche.
  bool get active => _track != null && (_ctrl != null || _loading || _error != null);

  void _onTick() => notifyListeners();

  Future<void> play(RadioTrack t) async {
    if (_track?.id == t.id && _ctrl != null) {
      toggle();
      return;
    }
    final session = ++_session;
    _track = t;
    _loading = true;
    _error = null;
    await _release();
    notifyListeners();
    try {
      final pb = await t.resolve();
      if (session != _session) return;
      final c = VideoPlayerController.networkUrl(Uri.parse(pb.url),
          formatHint: pb.protocol == 'hls' ? VideoFormat.hls : null);
      await c.initialize();
      if (session != _session) {
        await c.dispose();
        return;
      }
      c.addListener(_onTick);
      _ctrl = c;
      await c.play();
    } on TveException catch (e) {
      if (session == _session) _error = e.userMessage;
    } catch (_) {
      if (session == _session) _error = 'Lecture impossible.';
    }
    if (session == _session) {
      _loading = false;
      notifyListeners();
    }
  }

  /// Reprend une lecture déjà lancée ailleurs (ex. lecteur plein écran d'une radio).
  void adopt(RadioTrack t, VideoPlayerController c) {
    ++_session;
    final old = _ctrl;
    _track = t;
    _loading = false;
    _error = null;
    _ctrl = c..addListener(_onTick);
    if (old != null && old != c) {
      old.removeListener(_onTick);
      old.dispose();
    }
    notifyListeners();
  }

  void toggle() {
    final c = _ctrl;
    if (c == null) {
      if (_track != null && !_loading) {
        final t = _track!;
        _track = null;
        play(t);
      }
      return;
    }
    c.value.isPlaying ? c.pause() : c.play();
  }

  /// Met en pause (ouverture d'une vidéo ou d'un direct TV).
  void pause() => _ctrl?.pause();

  /// Arrête la lecture et masque la mini-barre.
  Future<void> stop() async {
    ++_session;
    _track = null;
    _loading = false;
    _error = null;
    await _release();
    notifyListeners();
  }

  Future<void> _release() async {
    final old = _ctrl;
    _ctrl = null;
    if (old != null) {
      old.removeListener(_onTick);
      await old.dispose();
    }
  }
}
