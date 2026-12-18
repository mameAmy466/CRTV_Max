import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/radio_player.dart';
import '../../services/video_session.dart';
import '../../services/app_data.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/first_frame.dart';
import '../widgets/live_loading.dart';
import '../widgets/focusable.dart';

/// Lecteur plein écran des directs (TV et radio).
///
/// Contrôles :
/// - centre : chaîne précédente · lecture/pause · chaîne suivante (+ « Revenir au direct »
///   après une pause) ;
/// - bas : barre des chaînes (↓ pour y descendre, ←/→ pour parcourir, OK pour zapper) ;
/// - contrôles masqués : ↑/↓ (et CH+/CH−) changent de chaîne, toute autre touche les affiche ;
/// - Retour : masque d'abord les contrôles, puis quitte le lecteur.
class LivePlayerScreen extends StatefulWidget {
  const LivePlayerScreen({super.key, required this.channel, this.channels, this.backLabel = 'Retour'});

  final Channel channel;

  /// Chaînes entre lesquelles zapper (par défaut : celles du même type, TV ou radio).
  final List<Channel>? channels;
  final String backLabel;

  static Future<void> open(BuildContext context, Channel channel,
      {List<Channel>? channels, String backLabel = 'Retour'}) {
    // Radio : le plein écran reprend la main (la lecture continuera en mini-lecteur à la sortie).
    // TV : la radio de fond se met en pause.
    channel.isRadio ? RadioPlayer.instance.stop() : RadioPlayer.instance.pause();
    // Sans fondu : l'écran noir du lecteur s'affiche aussitôt (sinon la page verte
    // d'en dessous reste visible pendant l'ouverture).
    // L'aperçu de la page Direct / du Guide libère son décodeur avant le plein écran.
    return FullscreenVideo.run(() => Navigator.of(context).push(PageRouteBuilder(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, __, ___) => LivePlayerScreen(channel: channel, channels: channels, backLabel: backLabel),
        )));
  }

  @override
  State<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends State<LivePlayerScreen> {
  late List<Channel> _list;
  late int _index;
  Channel get _ch => _list[_index];

  VideoPlayerController? _ctrl;
  String? _error;
  bool _connecting = false;
  bool _overlay = true;

  /// Première image affichée : avant, seul le logo de chargement est visible.
  bool _shown = false;

  /// Lecteur repris de l'aperçu (déjà en lecture : pas d'écran de chargement).
  VideoPlayerController? _adopted;

  /// Vrai après une pause : la lecture est en retard sur le direct.
  bool _behind = false;
  int _retries = 0;
  int _session = 0;

  Timer? _hideTimer;
  Timer? _retryTimer;
  Timer? _refreshTimer;

  final _root = FocusNode(debugLabel: 'live-root');
  final _play = FocusNode(debugLabel: 'live-play');
  final Map<String, FocusNode> _chipNodes = {};

  FocusNode _chipNode(String slug) => _chipNodes.putIfAbsent(slug, () => FocusNode(debugLabel: 'chip-$slug'));

  @override
  void initState() {
    super.initState();
    final source = widget.channels ?? AppData.channels;
    _list = source.where((c) => c.isRadio == widget.channel.isRadio).toList();
    _index = _list.indexWhere((c) => c.slug == widget.channel.slug);
    if (_index < 0) {
      _list = [widget.channel, ..._list];
      _index = 0;
    }
    HardwareKeyboard.instance.addHandler(_globalKey);
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) => _refreshNow());
    _start();
  }

  @override
  void dispose() {
    _session++;
    HardwareKeyboard.instance.removeHandler(_globalKey);
    _hideTimer?.cancel();
    _retryTimer?.cancel();
    _refreshTimer?.cancel();
    final c = _ctrl;
    if (c != null && _ch.isRadio && _error == null && c.value.isPlaying) {
      // Radio : la lecture continue dans le mini-lecteur (et hors de l'application).
      final track = RadioTrack.live(_ch);
      Future.microtask(() => RadioPlayer.instance.play(track));
    }
    c?.removeListener(_onTick);
    // Vidéo rendue à l'aperçu (qui continue la lecture) : on ne la libère pas ici.
    if (c != null && (_ch.isRadio || FullscreenVideo.ownsPlaying(c))) {
      FullscreenVideo.playing(null, null);
      c.dispose();
    }
    _root.dispose();
    _play.dispose();
    for (final n in _chipNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ Lecture
  Future<void> _start() async {
    final session = ++_session;
    _retryTimer?.cancel();
    _retryTimer = null;
    final old = _ctrl;
    setState(() {
      _ctrl = null;
      _error = null;
      _connecting = true;
      _shown = false;
    });
    FullscreenVideo.playing(null, null);
    await old?.dispose();
    // Ouverture depuis l'aperçu : on reprend son lecteur, la vidéo continue sans recharger.
    final lent = old == null ? FullscreenVideo.take(_ch.slug) : null;
    if (lent != null && !_ch.isRadio && lent.value.isInitialized && !lent.value.hasError) {
      lent.addListener(_onTick);
      await lent.setVolume(1);
      await lent.play();
      if (session != _session || !mounted) {
        lent.removeListener(_onTick);
        await lent.dispose();
        return;
      }
      FullscreenVideo.playing(_ch.slug, lent);
      setState(() {
        _adopted = lent;
        _ctrl = lent;
        _connecting = false;
        _behind = false;
        _retries = 0;
      });
      return;
    }
    if (lent != null) FullscreenVideo.releasing(lent.dispose());
    try {
      final pb = await api.live(_ch.slug);
      if (session != _session) return;
      // Décodeur vidéo de l'aperçu rendu avant d'en créer un nouveau.
      await FullscreenVideo.waitForRelease();
      if (session != _session) return;
      if (!pb.isNativelyPlayable) throw const TveException(0, 'playback_unavailable', 'Indisponible');
      final c = VideoPlayerController.networkUrl(
        Uri.parse(pb.url),
        formatHint: pb.protocol == 'hls' ? VideoFormat.hls : null,
        // Surface native (SurfaceView) : les décodeurs Realtek des TV sortent une image
        // VERTE en mode texture. Radio : texture (pas d'image, et la surface native plantait).
        viewType: _ch.isRadio ? VideoViewType.textureView : VideoViewType.platformView,
      );
      await c.initialize();
      if (session != _session || !mounted) {
        await c.dispose();
        return;
      }
      c.addListener(_onTick);
      await c.play();
      if (!_ch.isRadio) FullscreenVideo.playing(_ch.slug, c);
      setState(() {
        _ctrl = c;
        _connecting = false;
        _behind = false;
        _retries = 0;
      });
      _scheduleHide();
    } on TveException catch (e) {
      if (session == _session && mounted) {
        setState(() {
          _connecting = false;
          _error = e.userMessage;
        });
      }
    } catch (_) {
      if (session == _session && mounted) _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_retries >= 3) {
      setState(() {
        _connecting = false;
        _error = 'Le direct de ${_ch.name} est momentanément indisponible.';
      });
      _show();
      return;
    }
    _retries++;
    setState(() => _connecting = true);
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 2), _start);
  }

  void _onTick() {
    final c = _ctrl;
    if (c == null || !mounted) return;
    // URL signée expirée ou coupure : on redemande un descripteur de lecture.
    if (c.value.hasError && _retryTimer == null) _scheduleRetry();
    setState(() {});
  }

  Future<void> _refreshNow() async {
    try {
      final fresh = await api.channels(includeNow: true);
      if (!mounted) return;
      AppData.channels = fresh;
      final bySlug = {for (final c in fresh) c.slug: c};
      setState(() => _list = [for (final c in _list) bySlug[c.slug] ?? c]);
    } catch (_) {}
  }

  // ------------------------------------------------------------ Commandes
  void _zap(int delta) {
    if (_list.length < 2) return;
    setState(() => _index = (_index + delta) % _list.length);
    _start();
    _show(focusPlay: false);
  }

  void _select(Channel c) {
    final i = _list.indexWhere((x) => x.slug == c.slug);
    if (i < 0) return;
    if (i == _index && _error == null) {
      if (!(_ctrl?.value.isPlaying ?? true)) _togglePlay();
      _play.requestFocus();
      return;
    }
    setState(() => _index = i);
    _start();
    _play.requestFocus();
    _scheduleHide();
  }

  void _togglePlay() {
    final c = _ctrl;
    if (c == null) {
      _start();
      return;
    }
    if (c.value.isPlaying) {
      c.pause();
      setState(() => _behind = true);
    } else {
      c.play();
    }
    _show();
  }

  // ------------------------------------------------------------ Contrôles
  bool get _canAutoHide => !_ch.isRadio && _error == null && !_connecting && (_ctrl?.value.isPlaying ?? false);

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || !_canAutoHide) return;
      setState(() => _overlay = false);
      _root.requestFocus();
    });
  }

  void _show({bool focusPlay = true}) {
    if (!_overlay) {
      setState(() => _overlay = true);
      if (focusPlay) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _play.requestFocus();
          Future.delayed(const Duration(milliseconds: 120), () {
            if (mounted && _overlay && FocusManager.instance.primaryFocus == _root) _play.requestFocus();
          });
        });
      }
    }
    _scheduleHide();
  }

  void _hide() {
    _hideTimer?.cancel();
    setState(() => _overlay = false);
    _root.requestFocus();
  }

  bool _globalKey(KeyEvent e) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true || e is! KeyDownEvent) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _togglePlay();
      return true;
    }
    if (k == LogicalKeyboardKey.channelUp) {
      _zap(1);
      return true;
    }
    if (k == LogicalKeyboardKey.channelDown) {
      _zap(-1);
      return true;
    }
    if (_overlay) _scheduleHide();
    return false;
  }

  /// Touches reçues quand les contrôles sont masqués (focus sur la racine).
  KeyEventResult _onRootKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.goBack || k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.browserBack) {
      return KeyEventResult.ignored;
    }
    if (_overlay) {
      // Contrôles affichés mais focus resté sur la racine : on le rend au bouton Lecture.
      if (FocusManager.instance.primaryFocus == _root) {
        _play.requestFocus();
        _scheduleHide();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _zap(-1);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _zap(1);
    } else {
      _show();
    }
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------ UI
  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    final ready = c != null && c.value.isInitialized;
    final radio = _ch.isRadio;
    // Pendant le chargement du direct : uniquement le logo de chargement.
    final loading = !radio && !_shown && _error == null;
    final showOverlay = !loading && (_overlay || radio || _error != null);
    final slot = _ch.now?.current;
    final next = _ch.now?.next;

    return PopScope(
      // Retour : masque d'abord les contrôles (vidéo), puis quitte.
      canPop: !(showOverlay && !radio && _error == null),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hide();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _root,
          onKeyEvent: _onRootKey,
          child: radio
              ? _radioBody(ready && c.value.isPlaying, slot, next)
              : Stack(fit: StackFit.expand, children: [
                  // Image : vidéo, ou visuel pour la radio / pendant la connexion.
                  if (ready && !radio)
                    FirstFrame(
                      controller: c,
                      initiallyShown: identical(c, _adopted),
                      placeholder: _Backdrop(channel: _ch, radio: radio),
                      // Première image : vidéo plein écran, sans contrôles (une touche les affiche).
                      onShown: () {
                        _hideTimer?.cancel();
                        setState(() {
                          _shown = true;
                          _overlay = false;
                        });
                        _root.requestFocus();
                      },
                      child: Center(child: AspectRatio(aspectRatio: c.value.size.isEmpty ? 16 / 9 : c.value.aspectRatio, child: VideoPlayer(c))),
                    )
                  else if (_error == null)
                    _Backdrop(channel: _ch, radio: radio),
                  // Voile sous les contrôles
                  IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: showOverlay ? 1 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xB3000000), Color(0x40000000), Color(0xF0000000)],
                            stops: [0, .4, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Indicateur de connexion (même contrôles masqués)
                  // (Avant la vidéo, l'écran de chargement a déjà son propre indicateur.)
                  if (_connecting && _error == null && ready)
                    const Center(
                      child: SizedBox(
                        width: 150,
                        height: 150,
                        child: CircularProgressIndicator(color: AppColors.focus, strokeWidth: 3),
                      ),
                    ),
                  ExcludeFocus(
                    excluding: !showOverlay,
                    child: AnimatedOpacity(
                      opacity: showOverlay ? 1 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: Stack(children: [
                        // Retour
                        Positioned(
                            left: 96,
                            top: 54,
                            child:
                                _BackButton(label: widget.backLabel, onSelect: () => Navigator.of(context).maybePop())),
                        // Statut
                        Positioned(right: 96, top: 62, child: _StatusBadge(behind: _behind, connecting: _connecting)),
                        // Commandes centrales / erreur
                        Center(child: _error != null ? _errorBox() : _controls(ready && c.value.isPlaying)),
                        // Infos programme
                        Positioned(
                            left: 96,
                            right: 96,
                            bottom: 216,
                            child: _ProgramInfo(channel: _ch, slot: slot, next: next)),
                        // Barre des chaînes
                        Positioned(left: 0, right: 0, bottom: 34, child: _channelStrip()),
                      ]),
                    ),
                  ),
                ]),
        ),
      ),
    );
  }

  /// Lecteur radio : pochette de la station, infos du programme, égaliseur,
  /// commandes et liste des stations (pas d'image vidéo ni de contrôles masqués).
  Widget _radioBody(bool playing, ScheduleSlot? slot, ScheduleSlot? next) {
    final ch = _ch;
    final poster = slot?.showPoster;
    final now = DateTime.now();
    return Stack(fit: StackFit.expand, children: [
      const AppBackground(child: SizedBox.expand()),
      Positioned(
          left: 96,
          top: 54,
          child: _BackButton(label: widget.backLabel, onSelect: () => Navigator.of(context).maybePop())),
      Positioned(right: 96, top: 62, child: _StatusBadge(behind: _behind, connecting: _connecting)),
      Positioned(
        left: 96,
        right: 96,
        top: 160,
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          // Pochette : visuel du programme, sinon logo de la station.
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 440,
            height: 440,
            padding: EdgeInsets.all(poster != null ? 0 : 56),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFF13241B),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0x1FFFFFFF)),
              boxShadow: [
                BoxShadow(
                    color: (playing ? AppColors.focus : Colors.black).withValues(alpha: playing ? .16 : .4),
                    blurRadius: 60,
                    spreadRadius: 4),
              ],
            ),
            child: NetImage(poster ?? ch.logo,
                asset: poster == null ? ch.assetLogo : null,
                fit: poster != null ? BoxFit.cover : BoxFit.contain,
                placeholder: const Center(child: Icon(Icons.radio_rounded, size: 120, color: AppColors.textMuted))),
          ),
          const SizedBox(width: 80),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle)),
                const SizedBox(width: 12),
                const Text('RADIO EN DIRECT',
                    style: TextStyle(fontSize: 24, color: AppColors.accent, letterSpacing: 1.5)),
                if (ch.frequency != null) ...[
                  const SizedBox(width: 18),
                  Text('·  ${ch.frequency}', style: const TextStyle(fontSize: 24, color: AppColors.textDim)),
                ],
              ]),
              const SizedBox(height: 16),
              Text(ch.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 68, fontWeight: FontWeight.w600, height: 1.1)),
              const SizedBox(height: 12),
              Text(slot?.showTitle ?? 'En direct',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 36, color: AppColors.textDim, height: 1.25)),
              if (slot != null) ...[
                const SizedBox(height: 22),
                SizedBox(
                  width: 760,
                  child: Row(children: [
                    Text(slot.startLabel, style: const TextStyle(fontSize: 20, color: AppColors.textDim)),
                    const SizedBox(width: 16),
                    Expanded(child: ThinProgress(slot.progressAt(now), height: 5)),
                    const SizedBox(width: 16),
                    Text(slot.endLabel, style: const TextStyle(fontSize: 20, color: AppColors.textDim)),
                  ]),
                ),
              ],
              if (next != null) ...[
                const SizedBox(height: 14),
                Text('À suivre : ${next.startLabel}  ${next.showTitle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 24, color: AppColors.textMuted)),
              ],
              const SizedBox(height: 40),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                _error != null ? _errorBox() : _controls(playing),
                if (_error == null) ...[
                  const SizedBox(width: 48),
                  _Equalizer(playing: playing && !_connecting),
                ],
              ]),
            ]),
          ),
        ]),
      ),
      Positioned(left: 0, right: 0, bottom: 34, child: _channelStrip()),
    ]);
  }

  Widget _controls(bool playing) => RowFocusTrap(
        remember: false,
        preferred: _play,
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          _RoundControl(
            icon: Icons.skip_previous_rounded,
            label: _ch.isRadio ? 'Station préc.' : 'Chaîne préc.',
            onSelect: () => _zap(-1),
            enabled: _list.length > 1,
          ),
          const SizedBox(width: 56),
          TvFocusable(
            focusNode: _play,
            autofocus: true,
            reveal: false,
            onSelect: _togglePlay,
            builder: (_, f) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 114,
              height: 114,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: f ? const Color(0x33FFFFFF) : Colors.transparent,
                border: Border.all(color: f ? AppColors.focus : Colors.white54, width: 2),
              ),
              child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 76),
            ),
          ),
          const SizedBox(width: 56),
          _RoundControl(
            icon: Icons.skip_next_rounded,
            label: _ch.isRadio ? 'Station suiv.' : 'Chaîne suiv.',
            onSelect: () => _zap(1),
            enabled: _list.length > 1,
          ),
          if (_behind) ...[
            const SizedBox(width: 56),
            _RoundControl(icon: Icons.fiber_manual_record, label: 'Revenir au direct', onSelect: _start, red: true),
          ],
        ]),
      );

  Widget _errorBox() => Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.portable_wifi_off_rounded, size: 64, color: AppColors.textMuted),
        const SizedBox(height: 18),
        SizedBox(
          width: 900,
          child: Text(_error!,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, color: AppColors.textDim)),
        ),
        const SizedBox(height: 28),
        PillButton(
          label: 'RÉESSAYER',
          icon: Icons.refresh_rounded,
          focusNode: _play,
          autofocus: true,
          onSelect: () {
            _retries = 0;
            _start();
          },
        ),
      ]);

  Widget _channelStrip() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 96, bottom: 12),
          child: Text(
            _ch.isRadio ? 'Radios  ·  ↑ ↓ pour changer de station' : 'Chaînes  ·  ↑ ↓ pour changer de chaîne',
            style: const TextStyle(fontSize: 20, color: AppColors.textDim),
          ),
        ),
        HRow(
          height: 124,
          spacing: 16,
          padding: const EdgeInsets.symmetric(horizontal: 96),
          preferred: _chipNode(_ch.slug),
          children: [
            for (var i = 0; i < _list.length; i++)
              _ChannelChip(
                channel: _list[i],
                current: i == _index,
                focusNode: _chipNode(_list[i].slug),
                onSelect: () => _select(_list[i]),
              ),
          ],
        ),
      ]);
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.channel, required this.radio});
  final Channel channel;
  final bool radio;

  @override
  Widget build(BuildContext context) {
    final poster = channel.now?.current?.showPoster;
    if (radio) {
      return AppBackground(
        child: Align(
          alignment: const Alignment(0, -.45),
          child: SizedBox(
            width: 340,
            height: 240,
            child: NetImage(poster ?? channel.logo,
                asset: poster == null ? channel.assetLogo : null,
                fit: BoxFit.contain,
                placeholder: const SizedBox.shrink()),
          ),
        ),
      );
    }
    // TV : écran de chargement du direct jusqu'à la première image de la vidéo.
    return LiveLoading(logo: channel.logo, assetLogo: channel.assetLogo);
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.label, required this.onSelect});
  final String label;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => TvFocusable(
        onSelect: onSelect,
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
          Text(label, style: const TextStyle(fontSize: 27)),
        ]),
      );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.behind, required this.connecting});
  final bool behind;
  final bool connecting;

  @override
  Widget build(BuildContext context) {
    final label = connecting ? 'CONNEXION…' : (behind ? 'EN DIFFÉRÉ' : 'DIRECT');
    final color = behind || connecting ? AppColors.textDim : AppColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(color: const Color(0xCC1C2A23), borderRadius: BorderRadius.circular(4)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.circle, size: 16, color: color),
        const SizedBox(width: 14),
        Text(label, style: TextStyle(fontSize: 24, color: color)),
      ]),
    );
  }
}

/// Égaliseur animé (barres) : bouge pendant la lecture, au repos sinon.
class _Equalizer extends StatefulWidget {
  const _Equalizer({required this.playing});
  final bool playing;

  @override
  State<_Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<_Equalizer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(_Equalizer old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => SizedBox(
          height: 72,
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            for (var i = 0; i < 14; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Container(
                width: 6,
                height: widget.playing
                    ? 12 +
                        56 * (0.5 + 0.5 * math.sin((_c.value * 2 * math.pi) + i * 0.9)).abs() * (0.55 + (i % 4) * 0.15)
                    : 10,
                decoration: BoxDecoration(
                  color: i.isEven ? AppColors.focus : AppColors.accent,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ]),
        ),
      );
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    required this.icon,
    required this.label,
    required this.onSelect,
    this.enabled = true,
    this.red = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onSelect;
  final bool enabled;
  final bool red;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .35,
        child: TvFocusable(
          onSelect: enabled ? onSelect : null,
          reveal: false,
          builder: (_, f) => SizedBox(
            width: 120,
            height: 72,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: f ? const Color(0x33FFFFFF) : Colors.transparent,
                  border: Border.all(color: f ? AppColors.focus : Colors.white, width: 2),
                ),
                child: Icon(icon, size: red ? 26 : 40, color: red ? AppColors.accent : Colors.white),
              ),
              Positioned(
                top: 86,
                child: Text(label,
                    style: TextStyle(fontSize: 20, color: f ? AppColors.text : AppColors.textDim), softWrap: false),
              ),
            ]),
          ),
        ),
      );
}

class _ProgramInfo extends StatelessWidget {
  const _ProgramInfo({required this.channel, this.slot, this.next});
  final Channel channel;
  final ScheduleSlot? slot;
  final ScheduleSlot? next;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final s = slot;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        if (channel.logo != null || channel.assetLogo != null) ...[
          SizedBox(
            height: 46,
            width: 150,
            child: NetImage(channel.logo,
                asset: channel.assetLogo,
                fit: BoxFit.contain,
                alignment: Alignment.centerLeft,
                placeholder: const SizedBox.shrink()),
          ),
          const SizedBox(width: 20),
        ],
        Text(channel.name.toUpperCase(), style: const TextStyle(fontSize: 24, color: AppColors.accent)),
        if (channel.frequency != null) ...[
          const SizedBox(width: 16),
          Text('· ${channel.frequency}', style: const TextStyle(fontSize: 24, color: AppColors.textDim)),
        ],
      ]),
      const SizedBox(height: 14),
      Text(s?.showTitle ?? channel.name,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 60, height: 1.1)),
      const SizedBox(height: 14),
      Text(
        [
          if (s != null) '${s.startLabel} – ${s.endLabel}',
          if (next != null) 'À suivre : ${next!.startLabel} ${next!.showTitle}',
        ].join('    ·    '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 26, color: AppColors.textDim),
      ),
      if (s != null) ...[
        const SizedBox(height: 18),
        Row(children: [
          Text(s.startLabel, style: const TextStyle(fontSize: 20, color: AppColors.textDim)),
          const SizedBox(width: 18),
          Expanded(child: ThinProgress(s.progressAt(now), height: 5)),
          const SizedBox(width: 18),
          Text(s.endLabel, style: const TextStyle(fontSize: 20, color: AppColors.textDim)),
        ]),
      ],
    ]);
  }
}

class _ChannelChip extends StatelessWidget {
  const _ChannelChip({required this.channel, required this.current, required this.focusNode, required this.onSelect});
  final Channel channel;
  final bool current;
  final FocusNode focusNode;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final slot = channel.now?.current;
    return TvFocusable(
      outline: true,
      focusNode: focusNode,
      onSelect: onSelect,
      builder: (_, f) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 260,
        height: 120,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: f ? const Color(0xE61A3125) : const Color(0xCC13241B),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 38,
                child: NetImage(channel.logo,
                    asset: channel.assetLogo,
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    placeholder: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(channel.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18)),
                    )),
              ),
            ),
            if (current)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3)),
                child: const Text('EN COURS', style: TextStyle(fontSize: 13)),
              ),
          ]),
          const Spacer(),
          Text(slot?.showTitle ?? (channel.isRadio ? 'Radio en direct' : 'En direct'),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19)),
          const SizedBox(height: 8),
          ThinProgress(slot?.progressAt(DateTime.now()) ?? 0, height: 3),
        ]),
      ),
    );
  }
}
