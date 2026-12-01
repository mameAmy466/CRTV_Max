import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/resume_store.dart';
import '../../utils/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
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

  static Future<void> open(BuildContext context, PlayRequest request) =>
      Navigator.of(context).push(PageRouteBuilder(
        pageBuilder: (_, __, ___) => PlayerScreen(request: request),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _ctrl;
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
      if (!pb.isNativelyPlayable) {
        setState(() => _error = 'Ce contenu est diffusé sur ${pb.protocol == 'youtube' ? 'YouTube' : 'Dailymotion'} '
            'et ne peut pas être lu dans l’application TV.');
        return;
      }
      final old = _ctrl;
      final c = VideoPlayerController.networkUrl(
        Uri.parse(pb.url),
        formatHint: pb.protocol == 'hls' ? VideoFormat.hls : null,
      );
      _ctrl = c;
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
      _playFocus.requestFocus();
    }
    _scheduleHide();
  }

  bool _globalKey(KeyEvent e) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    if (e is! KeyDownEvent) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.mediaPlayPause || k == LogicalKeyboardKey.mediaPlay || k == LogicalKeyboardKey.mediaPause) {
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
    final showOverlay = _overlay || r.audioOnly || _error != null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _rootFocus,
        onKeyEvent: _onRootKey,
        child: Stack(fit: StackFit.expand, children: [
          if (r.audioOnly || !ready) _Artwork(request: r),
          if (ready && !r.audioOnly)
            Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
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
          if (_error == null && (!ready || c.value.isBuffering))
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
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.request});
  final PlayRequest request;

  @override
  Widget build(BuildContext context) {
    if (!request.audioOnly) {
      return Opacity(opacity: .5, child: NetImage(request.artwork, placeholder: const ColoredBox(color: Colors.black)));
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
                color: f ? Colors.white : const Color(0xFF14382A),
                border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 3),
              ),
              child: Icon(Icons.arrow_back_rounded, size: 30, color: f ? Colors.black : AppColors.text),
            ),
            const SizedBox(width: 24),
            Text(request.backLabel, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
      // Commandes centrales
      Align(
        alignment: const Alignment(0, -.02),
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                border: Border.all(color: f ? AppColors.focus : Colors.white54, width: f ? 4 : 2),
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
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.accent)),
          const SizedBox(height: 22),
          Text(request.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 66, fontWeight: FontWeight.w700, height: 1.1)),
          if (request.subtitle != null && request.subtitle!.isNotEmpty) ...[
            const SizedBox(height: 26),
            Text(request.subtitle!, style: const TextStyle(fontSize: 28, color: AppColors.textDim)),
          ],
          const SizedBox(height: 40),
          _Timeline(progress: progress.clamp(0.0, 1.0)),
          const SizedBox(height: 14),
          Row(children: [
            if (hasTimeline)
              Text('${clock(v.position)} / ${clock(v.duration)}',
                  style: const TextStyle(fontSize: 22, color: AppColors.textDim)),
            const Spacer(),
            if (request.live)
              TvFocusable(
                onSelect: onLive,
                reveal: false,
                builder: (_, f) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 206,
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C2A23),
                    border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 3),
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

class _Timeline extends StatelessWidget {
  const _Timeline({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SizedBox(
          height: 24,
          child: Stack(alignment: Alignment.centerLeft, children: [
            Container(height: 4, color: const Color(0xFF3E5A4C)),
            Container(height: 4, width: box.maxWidth * progress, color: Colors.white),
            Positioned(
              left: (box.maxWidth * progress - 11).clamp(0.0, box.maxWidth - 22),
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              ),
            ),
          ]),
        ),
      );
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.icon, required this.label, required this.onSelect});
  final IconData icon;
  final String label;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TvFocusable(
          onSelect: onSelect,
          reveal: false,
          builder: (_, f) => Column(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: f ? AppColors.focus : Colors.white, width: f ? 3 : 2),
              ),
              child: Icon(icon, size: 34),
            ),
            const SizedBox(height: 14),
            Text(label, style: const TextStyle(fontSize: 21)),
          ]),
        ),
      );
}
