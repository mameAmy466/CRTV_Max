import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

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

/// Lecteur radio global.
///
/// - La lecture continue quand on change d'onglet ou d'écran (mini-lecteur en bas de l'écran).
/// - Elle continue aussi quand on quitte l'application : un service de lecture Android
///   (audio_service) garde la radio active et affiche la carte « En cours de lecture »
///   du téléviseur, contrôlable à la télécommande (Lecture/Pause, Stop).
class RadioPlayer extends ChangeNotifier {
  RadioPlayer._();
  static final RadioPlayer instance = RadioPlayer._();

  _RadioHandler? _handler;
  Future<_RadioHandler?>? _initializing;

  RadioTrack? _track;
  bool _loading = false;
  String? _error;
  bool _ready = false;
  int _session = 0;

  RadioTrack? get track => _track;
  bool get loading => _loading;
  String? get error => _error;
  bool get playing => _handler?.player.playing ?? false;

  /// Vrai quand une piste est chargée (en lecture ou en pause) : la mini-barre s'affiche.
  bool get active => _track != null && (_ready || _loading || _error != null);

  /// Démarre le service de lecture au premier usage.
  Future<_RadioHandler?> _ensure() => _initializing ??= () async {
        try {
          final h = await AudioService.init(
            builder: _RadioHandler.new,
            config: const AudioServiceConfig(
              androidNotificationChannelId: 'group.acan.crtv_max.radio',
              androidNotificationChannelName: 'Radio CRTV',
              androidNotificationOngoing: false,
              androidStopForegroundOnPause: false,
            ),
          );
          h.player.playerStateStream.listen((_) => notifyListeners());
          h.onStopped = _onExternalStop;
          return _handler = h;
        } catch (e) {
          debugPrint('audio_service indisponible : $e');
          final h = _RadioHandler();
          h.player.playerStateStream.listen((_) => notifyListeners());
          return _handler = h;
        }
      }();

  /// Arrêt depuis la carte du téléviseur ou la touche Stop hors de l'application.
  void _onExternalStop() {
    ++_session;
    _track = null;
    _ready = false;
    _loading = false;
    _error = null;
    notifyListeners();
  }

  Future<void> play(RadioTrack t) async {
    if (_track?.id == t.id && _ready) {
      toggle();
      return;
    }
    final session = ++_session;
    _track = t;
    _loading = true;
    _ready = false;
    _error = null;
    notifyListeners();
    try {
      final h = await _ensure();
      if (h == null || session != _session) return;
      final pb = await t.resolve();
      if (session != _session) return;
      await h.load(t, pb.url);
      if (session != _session) return;
      _ready = true;
      _loading = false;
      notifyListeners();
      await h.play();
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

  void toggle() {
    final h = _handler;
    if (h == null || !_ready) {
      if (_track != null && !_loading) {
        final t = _track!;
        _track = null;
        play(t);
      }
      return;
    }
    h.player.playing ? h.pause() : h.play();
  }

  /// Met en pause (ouverture d'une vidéo ou d'un direct TV).
  void pause() {
    if (_ready) _handler?.pause();
  }

  /// Arrête la lecture, masque la mini-barre et la carte du téléviseur.
  Future<void> stop() async {
    ++_session;
    _track = null;
    _ready = false;
    _loading = false;
    _error = null;
    notifyListeners();
    await _handler?.stop();
  }
}

/// Session média Android : notification / carte « En cours de lecture » et touches média.
class _RadioHandler extends BaseAudioHandler {
  _RadioHandler() {
    player.playbackEventStream.listen((_) => _broadcast());
    player.playingStream.listen((_) => _broadcast());
  }

  final player = AudioPlayer();
  VoidCallback? onStopped;

  Future<void> load(RadioTrack t, String url) async {
    mediaItem.add(MediaItem(
      id: t.id,
      title: t.title,
      artist: t.channelName,
      album: t.subtitle,
      artUri: _uri(t.logo ?? t.artwork),
      isLive: t.live,
    ));
    await player.setUrl(url);
  }

  static Uri? _uri(String? s) => s == null || !s.startsWith('http') ? null : Uri.tryParse(s);

  void _broadcast() {
    final playing = player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: [playing ? MediaControl.pause : MediaControl.play, MediaControl.stop],
      androidCompactActionIndices: const [0, 1],
      systemActions: const {MediaAction.playPause},
      processingState: switch (player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
    ));
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> stop() async {
    await player.stop();
    playbackState.add(playbackState.value.copyWith(processingState: AudioProcessingState.idle, playing: false));
    await super.stop();
    onStopped?.call();
  }
}
