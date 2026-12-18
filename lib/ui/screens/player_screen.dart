import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/radio_player.dart';
import '../../services/video_session.dart';
import '../../services/resume_store.dart';
import '../../utils/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/first_frame.dart';
import '../widgets/live_loading.dart';
import '../widgets/focusable.dart';

/// Demande de lecture : la résolution de l'URL est différée car les URLs sont signées
/// et expirent (≈10 min) — on la récupère juste avant de lire.
class PlayRequest {
  const PlayRequest({
    required this.title,
    required this.resolve,
    this.kicker,
    this.subtitle,
    this.artwork,
    this.live = false,
    this.audioOnly = false,
    this.startAt,
    this.resumeVideo,
    this.backLabel = 'Retour',
  });

  final String title;

  /// Ligne rouge au-dessus du titre, ex. « CRTV / JOURNAUX TV ».
  final String? kicker;

  /// Ligne sous le titre, ex. « 09:00 – 13:30 · Poste National ».
  final String? subtitle;
  final String? artwork;
  final bool live;
  final bool audioOnly;
  final int? startAt; // secondes
  final Video? resumeVideo; // pour « Reprendre la lecture »
  final String backLabel;
  final Future<Playback> Function() resolve;
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.request});
  final PlayRequest request;

  static Future<void> open(BuildContext context, PlayRequest request) {
    // Une seule source audio à la fois : la radio de fond se met en pause.
    RadioPlayer.instance.pause();
    return FullscreenVideo.run(() => Navigator.of(context).push(PageRouteBuilder(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, __, ___) => PlayerScreen(request: request),
        )));
  }

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _ctrl;

  /// Première image affichée (avant : écran de chargement, sans autre indicateur).
  bool _shown = false;
  String? _error;
  bool _overlay = true;
  Timer? _hideTimer;
  Timer? _retryTimer;
  final _rootFocus = FocusNode(debugLabel: 'player-root');
  final _playFocus = FocusNode(debugLabel: 'player-play');

  PlayRequest get r => widget.request;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_globalKey);
    _start();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    try {
      final pb = await r.resolve();
      await FullscreenVideo.waitForRelease();
      if (!pb.isNativelyPlayable) {
        setState(() => _error = 'Ce contenu est diffusé sur ${pb.protocol == 'youtube' ? 'YouTube' : 'Dailymotion'} '
            'et ne peut pas être lu dans l’application TV.');
        return;
      }
      final old = _ctrl;
      final c = VideoPlayerController.networkUrl(
        Uri.parse(pb.url),
        formatHint: pb.protocol == 'hls' ? VideoFormat.hls : null,
        // Plein écran : surface vidéo native d'Android (noire jusqu'à la première image,
        // jamais verte comme la texture). Audio seul : mode texture habituel.
        // Surface native : en mode texture, les décodeurs Realtek donnent une image verte.
        viewType: r.audioOnly ? VideoViewType.textureView : VideoViewType.platformView,
      );
      _ctrl = c;
      _shown = false;
      old?.removeListener(_onTick);
      await old?.dispose();
      c.addListener(_onTick);
      await c.initialize();
      if (r.startAt != null && !r.live && old == null) {
        await c.seekTo(Duration(seconds: r.startAt!));
      }
      await c.play();
      if (!mounted) return;
      setState(() {});
      _scheduleHide();
    } on TveException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } catch (_) {
      if (mounted) setState(() => _error = 'La lecture a échoué. Vérifiez votre connexion puis réessayez.');
    }
  }

  void _onTick() {
    final c = _ctrl;
    if (c == null || !mounted) return;
    if (c.value.hasError && _error == null) {
      if (r.live) {
        // URL signée expirée ou coupure réseau : on redemande un descripteur.
        _retryTimer?.cancel();
        _retryTimer = Timer(const Duration(seconds: 2), _start);
      } else {
        setState(() => _error = 'La lecture a été interrompue.');
      }
    }
    setState(() {});
  }

  // --------------------------------------------------------------- Overlay
  void _scheduleHide() {
    _hideTimer?.cancel();
    if (r.audioOnly || _error != null) return;
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || !(_ctrl?.value.isPlaying ?? false)) return;
      setState(() => _overlay = false);
      _rootFocus.requestFocus();
    });
  }

  void _show() {
    if (!_overlay) {
      setState(() => _overlay = true);
      _focusPlay();
    }
    _scheduleHide();
  }

  /// Rend le focus au bouton Lecture une fois les contrôles réaffichés
  /// (ils ne sont focalisables qu'après la reconstruction).
  void _focusPlay() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_overlay) return;
      _playFocus.requestFocus();
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted && _overlay && !_playFocus.hasFocus && FocusManager.instance.primaryFocus == _rootFocus) {
          _playFocus.requestFocus();
        }
      });
    });
  }

  bool _globalKey(KeyEvent e) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    if (e is! KeyDownEvent) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _togglePlay();
      return true;
    }
    if (k == LogicalKeyboardKey.mediaRewind) {
      _seek(-10);
      return true;
    }
    if (k == LogicalKeyboardKey.mediaFastForward) {
      _seek(10);
      return true;
    }
    _scheduleHide();
    return false;
  }

  KeyEventResult _onRootKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.goBack || k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.browserBack) {
      return KeyEventResult.ignored;
    }
    if (!_overlay) {
      _show();
      return KeyEventResult.handled;
    }
    // Contrôles affichés mais focus resté sur la racine : on le rend au bouton Lecture.
    if (FocusManager.instance.primaryFocus == _rootFocus) {
      _playFocus.requestFocus();
      _scheduleHide();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // -------------------------------------------------------------- Commandes
  void _togglePlay() {
    final c = _ctrl;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      c.pause();
      _saveResume();
    } else {
      c.play();
    }
    _show();
  }

  void _seek(int seconds) {
    final c = _ctrl;
    if (c == null || r.live || !c.value.isInitialized) return;
    var target = c.value.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > c.value.duration) target = c.value.duration;
    c.seekTo(target);
    _show();
  }

  void _goLive() {
    if (r.live) _start();
    _show();
  }

  void _saveResume() {
    final v = r.resumeVideo;
    final c = _ctrl;
    if (v == null || c == null || !c.value.isInitialized) return;
    ResumeStore.save(ResumeEntry(
      slug: v.slug,
      title: v.title,
      thumbnail: v.thumbnail,
      showTitle: v.show?.name,
      position: c.value.position.inSeconds,
      duration: c.value.duration.inSeconds > 0 ? c.value.duration.inSeconds : (v.duration ?? 0),
      updatedAt: DateTime.now(),
    ));
  }

  @override
  void dispose() {
    _saveResume();
    HardwareKeyboard.instance.removeHandler(_globalKey);
    _hideTimer?.cancel();
    _retryTimer?.cancel();
    _ctrl?.removeListener(_onTick);
    _ctrl?.dispose();
    _rootFocus.dispose();
    _playFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    final ready = c != null && c.value.isInitialized;
    // Pendant le chargement de la vidéo : uniquement le logo de chargement.
    final loading = !r.audioOnly && !_shown && _error == null;
    final showOverlay = !loading && (_overlay || r.audioOnly || _error != null);
    // Retour : si les contrôles sont affichés, on les masque ; sinon on quitte le lecteur.
    final canHide = showOverlay && !r.audioOnly && _error == null && ready;
    return PopScope(
      canPop: !canHide,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _hideTimer?.cancel();
        setState(() => _overlay = false);
        _rootFocus.requestFocus();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _rootFocus,
          onKeyEvent: _onRootKey,
          child: Stack(fit: StackFit.expand, children: [
            // En cas d'erreur, plus d'anneau de chargement derrière le message.
            if (r.audioOnly || (!ready && _error == null)) _Artwork(request: r),
            if (ready && !r.audioOnly)
              FirstFrame(
                controller: c,
                placeholder: _Artwork(request: r),
                // Première image : vidéo plein écran, sans contrôles (une touche les affiche).
                onShown: () {
                  _hideTimer?.cancel();
                  setState(() {
                    _shown = true;
                    _overlay = false;
                  });
                  _rootFocus.requestFocus();
                },
                child: Center(child: AspectRatio(aspectRatio: c.value.size.isEmpty ? 16 / 9 : c.value.aspectRatio, child: VideoPlayer(c))),
              ),
            // Voile sombre sous les commandes.
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: showOverlay ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xAA000000), Color(0x66000000), Color(0xE6000000)],
                      stops: [0, .45, 1],
                    ),
                  ),
                ),
              ),
            ),
            if (_error == null && (r.audioOnly ? (!ready || c.value.isBuffering) : (_shown && ready && c.value.isBuffering)))
              const Center(
                child: SizedBox(
                  width: 150,
                  height: 150,
                  child: CircularProgressIndicator(color: AppColors.focus, strokeWidth: 3),
                ),
              ),
            if (_error != null)
              ErrorPanel(message: _error!, onRetry: _start)
            else
              ExcludeFocus(
                excluding: !showOverlay,
                child: AnimatedOpacity(
                  opacity: showOverlay ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: _Controls(
                    request: r,
                    ctrl: ready ? c : null,
                    playFocus: _playFocus,
                    onBack: () => Navigator.of(context).maybePop(),
                    onToggle: _togglePlay,
                    onSeek: _seek,
                    onLive: _goLive,
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.request});
  final PlayRequest request;

  @override
  Widget build(BuildContext context) {
    if (!request.audioOnly) {
      return const LiveLoading();
    }
    return AppBackground(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 220),
          child: SizedBox(width: 380, height: 380, child: NetImage(request.artwork, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.request,
    required this.ctrl,
    required this.playFocus,
    required this.onBack,
    required this.onToggle,
    required this.onSeek,
    required this.onLive,
  });

  final PlayRequest request;
  final VideoPlayerController? ctrl;
  final FocusNode playFocus;
  final VoidCallback onBack;
  final VoidCallback onToggle;
  final ValueChanged<int> onSeek;
  final VoidCallback onLive;

  @override
  Widget build(BuildContext context) {
    final v = ctrl?.value;
    final playing = v?.isPlaying ?? false;
    final hasTimeline = !request.live && v != null && v.duration > Duration.zero;
    final progress = hasTimeline ? v.position.inMilliseconds / v.duration.inMilliseconds : 1.0;
    return Stack(children: [
      // Retour
      Positioned(
        left: 96,
        top: 54,
        child: TvFocusable(
          onSelect: onBack,
          reveal: false,
          builder: (_, f) => Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: f ? const Color(0xFF0A120E) : const Color(0xFF14382A),
                border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
              ),
              child: Icon(Icons.arrow_back_rounded, size: 30, color: f ? AppColors.text : AppColors.text),
            ),
            const SizedBox(width: 24),
            Text(request.backLabel, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w400)),
          ]),
        ),
      ),
      // Commandes centrales
      Center(
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (!request.live) _SkipButton(icon: Icons.fast_rewind_rounded, label: '-10s', onSelect: () => onSeek(-10)),
          if (!request.live) const SizedBox(width: 48),
          TvFocusable(
            focusNode: playFocus,
            autofocus: true,
            reveal: false,
            onSelect: onToggle,
            builder: (_, f) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 114,
              height: 114,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: f ? AppColors.focus : Colors.white54, width: 2),
              ),
              child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 76),
            ),
          ),
          if (!request.live) const SizedBox(width: 48),
          if (!request.live) _SkipButton(icon: Icons.fast_forward_rounded, label: '+10s', onSelect: () => onSeek(10)),
        ]),
      ),
      // Infos + timeline
      Positioned(
        left: 96,
        right: 96,
        bottom: 72,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (request.kicker != null)
            Text(request.kicker!.toUpperCase(),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w400, color: AppColors.accent)),
          const SizedBox(height: 22),
          Text(request.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 66, fontWeight: FontWeight.w400, height: 1.1)),
          if (request.subtitle != null && request.subtitle!.isNotEmpty) ...[
            const SizedBox(height: 26),
            Text(request.subtitle!, style: const TextStyle(fontSize: 28, color: AppColors.textDim)),
          ],
          const SizedBox(height: 40),
          _SeekBar(
            ctrl: hasTimeline ? ctrl : null,
            progress: progress.clamp(0.0, 1.0),
            onToggle: onToggle,
          ),
          const SizedBox(height: 14),
          Row(children: [
            if (hasTimeline)
              Text('${clock(v.position)} / ${clock(v.duration)}',
                  style: const TextStyle(fontSize: 22, color: AppColors.textDim)),
            const Spacer(),
            if (request.live)
              TvFocusable(
                outline: true,
                onSelect: onLive,
                reveal: false,
                builder: (_, f) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 206,
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C2A23),
                  ),
                  child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.circle, size: 18, color: AppColors.accent),
                    SizedBox(width: 18),
                    Text('LIVE', style: TextStyle(fontSize: 28, color: AppColors.accent, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ),
          ]),
        ]),
      ),
    ]);
  }
}

/// Barre de progression pilotable à la télécommande (VOD uniquement) :
/// ← / → déplacent la tête de lecture (10 s, puis 30 s en maintenant la touche),
/// la position est appliquée après un court délai ou tout de suite avec OK.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.ctrl, required this.progress, required this.onToggle});
  final VideoPlayerController? ctrl;
  final double progress;
  final VoidCallback onToggle;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  bool _focused = false;
  Duration? _target; // position visée pendant le déplacement
  Timer? _commit;

  @override
  void dispose() {
    _commit?.cancel();
    super.dispose();
  }

  void _apply() {
    final c = widget.ctrl;
    final t = _target;
    _commit?.cancel();
    if (c != null && t != null) c.seekTo(t);
    setState(() => _target = null);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final c = widget.ctrl;
    if (c == null || e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      final step = Duration(seconds: e is KeyRepeatEvent ? 30 : 10);
      final from = _target ?? c.value.position;
      var t = k == LogicalKeyboardKey.arrowRight ? from + step : from - step;
      if (t < Duration.zero) t = Duration.zero;
      if (t > c.value.duration) t = c.value.duration;
      setState(() => _target = t);
      _commit?.cancel();
      _commit = Timer(const Duration(milliseconds: 700), _apply);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.gameButtonA) {
      _target != null ? _apply() : widget.onToggle();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final enabled = c != null;
    final dur = c?.value.duration ?? Duration.zero;
    final p = _target != null && dur > Duration.zero ? _target!.inMilliseconds / dur.inMilliseconds : widget.progress;
    final f = _focused && enabled;
    return Focus(
      canRequestFocus: enabled,
      skipTraversal: !enabled,
      onFocusChange: (v) => setState(() => _focused = v),
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final knob = f ? 30.0 : 22.0;
          final x = (w * p).clamp(0.0, w);
          return SizedBox(
            height: 70,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
              Container(height: f ? 8 : 4, color: const Color(0xFF3E5A4C)),
              Container(height: f ? 8 : 4, width: x, color: f ? AppColors.focus : Colors.white),
              Positioned(
                left: (x - knob / 2).clamp(0.0, w - knob),
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: f ? Border.all(color: AppColors.focus, width: 2) : null,
                  ),
                ),
              ),
              if (_target != null)
                Positioned(
                  left: (x - 60).clamp(0.0, w - 120),
                  top: -30,
                  child: Container(
                    width: 120,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    color: const Color(0xCC000000),
                    child: Text(clock(_target!), style: const TextStyle(fontSize: 22)),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.icon, required this.label, required this.onSelect});
  final IconData icon;
  final String label;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => TvFocusable(
        onSelect: onSelect,
        reveal: false,
        builder: (_, f) => SizedBox(
          width: 80,
          height: 60,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: f ? AppColors.focus : Colors.white, width: 2),
              ),
              child: Icon(icon, size: 34),
            ),
            Positioned(
              top: 74,
              child: Text(label, style: const TextStyle(fontSize: 21)),
            ),
          ]),
        ),
      );
}
