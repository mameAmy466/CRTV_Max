import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../services/settings.dart';
import '../../services/video_session.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/first_frame.dart';
import '../widgets/live_loading.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'shell.dart';

/// « Les directs » : aperçu en direct de la chaîne sélectionnée + liste des chaînes.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  late Future<List<Channel>> _future = _load();
  Channel? _selected;

  Future<List<Channel>> _load() async {
    final list = await api.channels(includeNow: true);
    AppData.channels = list;
    return list;
  }

  /// OK sur une chaîne : elle passe dans l'aperçu ; OK sur la chaîne déjà en aperçu : plein écran.
  void _choose(Channel c, Channel current) {
    if (c.slug == current.slug) {
      Go.channel(context, c, backLabel: 'Retour aux directs');
    } else {
      setState(() => _selected = c);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: FutureBuilder<List<Channel>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorPanel(
              message: 'Impossible de charger les chaînes.',
              onRetry: () => setState(() => _future = _load()),
            );
          }
          if (!snap.hasData) return const SkeletonPage(visualFirst: true, padding: EdgeInsets.fromLTRB(96, 20, 0, 0));
          final channels = snap.data!;
          if (channels.isEmpty) return const EmptyPanel('Aucune chaîne disponible.');
          final sel = _selected ?? channels.firstWhere((c) => !c.isRadio, orElse: () => channels.first);
          return SingleChildScrollView(
            padding: const EdgeInsets.only(top: 18, bottom: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RevealScope(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 96),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 640, child: LivePreview(key: ValueKey(sel.slug), channel: sel)),
                    const SizedBox(width: 56),
                    Expanded(child: _NowInfo(channel: sel)),
                  ]),
                ),
              ),
              const SizedBox(height: 28),
              RevealScope(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 96),
                    child: Row(children: [
                      const Text.rich(
                          TextSpan(children: [
                            TextSpan(text: 'NOS CHAINES ', style: TextStyle(fontWeight: FontWeight.w400)),
                            TextSpan(
                                text: 'EN DIRECT',
                                style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w400)),
                          ]),
                          style: TextStyle(fontSize: 31)),
                      const SizedBox(width: 100),
                      Icon(Icons.keyboard_double_arrow_right_rounded,
                          size: 34, color: AppColors.text.withValues(alpha: .8)),
                    ]),
                  ),
                  const SizedBox(height: 20),
                  HRow(
                    height: 290,
                    spacing: 22,
                    perScreen: 4,
                    padding: const EdgeInsets.symmetric(horizontal: 96),
                    children: [
                      for (var i = 0; i < channels.length; i++)
                        _ChannelTile(
                          channel: channels[i],
                          playing: channels[i].slug == sel.slug,
                          autofocus: channels[i].slug == sel.slug,
                          onSelect: () => _choose(channels[i], sel),
                        ),
                    ],
                  ),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _NowInfo extends StatelessWidget {
  const _NowInfo({required this.channel});
  final Channel channel;

  @override
  Widget build(BuildContext context) {
    final cur = channel.now?.current;
    final slot = cur ?? channel.now?.next;
    return FutureBuilder<Show?>(
      future: slot == null ? Future.value(null) : api.show(slot.showSlug).then<Show?>((s) => s).catchError((_) => null),
      builder: (context, snap) {
        final show = snap.data;
        final cat = show != null && show.categories.isNotEmpty ? show.categories.first.name : null;
        final desc = htmlToText(show?.description);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            [channel.name, cat].whereType<String>().join('  /  ').toUpperCase(),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w400, color: AppColors.textMuted),
          ),
          const SizedBox(height: 26),
          Text(slot?.showTitle ?? channel.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 60, fontWeight: FontWeight.w400, height: 1.1)),
          const SizedBox(height: 22),
          if (slot != null)
            Text(
              '${slot.startLabel} – ${slot.endLabel}    •    ${cur != null ? 'EN COURS' : 'PROCHAINEMENT'}',
              style: const TextStyle(fontSize: 22, color: AppColors.textMuted),
            ),
          const SizedBox(height: 40),
          Text(
            desc.isNotEmpty
                ? desc
                : (channel.description != null
                    ? htmlToText(channel.description)
                    : 'Suivez ${channel.name} en direct, partout au Cameroun.'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 26, color: AppColors.textDim, height: 1.25),
          ),
        ]);
      },
    );
  }
}

/// Lecteur intégré (aperçu du direct) avec barre de commandes.
class LivePreview extends StatefulWidget {
  const LivePreview({
    super.key,
    required this.channel,
    this.badge = '• DIRECT',
    this.barHeight = 88,
    this.backLabel = 'Retour aux directs',
    this.playFocus,
  });
  final FocusNode? playFocus;
  final Channel channel;
  final String badge;
  final double barHeight;
  final String backLabel;

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  VideoPlayerController? _c;
  bool _failed = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    FullscreenVideo.active.addListener(_onFullscreen);
    if (AppSettings.instance.autoplay.value && FullscreenVideo.active.value == 0) _start();
  }

  /// Lecteur repris du plein écran (déjà en lecture : pas d'écran de chargement).
  VideoPlayerController? _adopted;

  void _tick() {
    if (mounted) setState(() {});
  }

  /// Plein écran ouvert : le lecteur lui est confié (la vidéo continue sans
  /// recharger) ; fermé : l'aperçu le reprend.
  void _onFullscreen() {
    if (!mounted) return;
    if (FullscreenVideo.active.value > 0) {
      final old = _c;
      if (old == null) return;
      old.removeListener(_tick);
      setState(() {
        _c = null;
        _failed = false;
      });
      if (old.value.isInitialized && !old.value.hasError && !widget.channel.isRadio) {
        FullscreenVideo.lend(widget.channel.slug, old);
      } else {
        FullscreenVideo.releasing(old.dispose());
      }
    } else if (_c == null) {
      final back = FullscreenVideo.take(widget.channel.slug);
      if (back != null) {
        back.addListener(_tick);
        back.setVolume(_muted ? 0 : 1);
        setState(() {
          _c = back;
          _adopted = back;
          _failed = false;
        });
      } else if (AppSettings.instance.autoplay.value) {
        _start();
      }
    }
  }

  Future<void> _start() async {
    if (_failed) setState(() => _failed = false);
    VideoPlayerController? c;
    try {
      final pb = await api.live(widget.channel.slug);
      if (!pb.isNativelyPlayable || !mounted || FullscreenVideo.active.value > 0) return;
      c = VideoPlayerController.networkUrl(
        Uri.parse(pb.url),
        formatHint: pb.protocol == 'hls' ? VideoFormat.hls : null,
        // Surface native : en mode texture, les décodeurs Realtek donnent une carte verte.
        viewType: VideoViewType.platformView,
      );
      _c = c;
      c.addListener(_tick);
      await c.initialize();
      if (_c != c) return; // libéré entre-temps (plein écran ouvert)
      await c.setVolume(_muted ? 0 : 1);
      await c.play();
    } catch (_) {
      // Erreur due à la libération pour le plein écran : rien à signaler.
      if (mounted && _c == c && c != null) setState(() => _failed = true);
      if (mounted && c == null) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    FullscreenVideo.active.removeListener(_onFullscreen);
    final c = _c;
    c?.removeListener(_tick);
    if (c != null) FullscreenVideo.releasing(c.dispose());
    super.dispose();
  }

  /// Vidéo plein cadre : un direct 16/9 (ou proche) occupe toute la carte ; un
  /// format très différent est affiché entier, centré.
  Widget _fill(VideoPlayerController c) {
    final ar = c.value.size.isEmpty ? 16 / 9 : c.value.aspectRatio;
    if ((ar - 16 / 9).abs() < .25) return SizedBox.expand(child: VideoPlayer(c));
    return Center(child: AspectRatio(aspectRatio: ar, child: VideoPlayer(c)));
  }

  void _toggle() {
    final c = _c;
    if (c == null) {
      _start();
      return;
    }
    c.value.isPlaying ? c.pause() : c.play();
  }

  void _mute() {
    setState(() => _muted = !_muted);
    _c?.setVolume(_muted ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final ch = widget.channel;
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    final slot = ch.now?.current ?? ch.now?.next;
    return Column(children: [
      // Zone vidéo au format 16/9 : le direct remplit toute la carte (une surface
      // native ne peut pas être rognée, la carte a donc le format de la vidéo).
      AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: Colors.black),
          if (ready && !ch.isRadio)
            FirstFrame(
              controller: c,
              initiallyShown: identical(c, _adopted),
              // Noir + chargement jusqu'à la première image (pas d'image de programme).
              placeholder: LiveLoading(logo: ch.logo, assetLogo: ch.assetLogo, compact: true),
              child: _fill(c),
            )
          else if (c == null || ch.isRadio)
            Opacity(
              opacity: .6,
              child: NetImage(ch.isRadio ? (slot?.showPoster ?? ch.logo) : slot?.showPoster ?? ch.logo,
                  asset: slot?.showPoster == null ? ch.assetLogo : null,
                  fit: ch.isRadio ? BoxFit.contain : BoxFit.cover),
            ),
          if (c != null && !ready && !_failed && !ch.isRadio)
            LiveLoading(logo: ch.logo, assetLogo: ch.assetLogo, compact: true),
          if (c != null && !ready && !_failed && ch.isRadio)
            const Center(child: CircularProgressIndicator(color: AppColors.focus)),
          if (_failed)
            const Center(
              child: Text('Aperçu indisponible', style: TextStyle(fontSize: 24, color: AppColors.textDim)),
            ),
          Positioned(
            left: 24,
            top: 24,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3)),
              child: Text(widget.badge, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400)),
            ),
          ),
        ]),
      ),
      Container(
        height: widget.barHeight,
        color: const Color(0xFF13201A),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(children: [
          _IconBtn(
              focusNode: widget.playFocus,
              icon: ready && c.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              onSelect: _toggle),
          const SizedBox(width: 10),
          _IconBtn(icon: _muted ? Icons.volume_off_outlined : Icons.volume_up_outlined, onSelect: _mute),
          const SizedBox(width: 24),
          Text('${ch.name}  •  ${ch.isRadio ? (ch.frequency ?? 'RADIO') : 'HD'}',
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w400)),
          const Spacer(),
          _IconBtn(
            icon: Icons.fullscreen_rounded,
            filled: true,
            // L'aperçu se libère tout seul à l'ouverture du plein écran et repart au retour.
            onSelect: () => Go.channel(context, ch, backLabel: widget.backLabel),
          ),
        ]),
      ),
    ]);
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.onSelect, this.filled = false, this.focusNode});
  final FocusNode? focusNode;
  final IconData icon;
  final VoidCallback onSelect;
  final bool filled;

  @override
  Widget build(BuildContext context) => TvFocusable(
        focusNode: focusNode,
        outline: true,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: f ? const Color(0xFF0A120E) : (filled ? const Color(0xFF1F4A37) : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 38, color: f ? AppColors.text : AppColors.text),
        ),
      );
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({required this.channel, required this.onSelect, this.playing = false, this.autofocus = false});
  final Channel channel;
  final VoidCallback onSelect;
  final bool playing;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cur = channel.now?.current;
    final slot = cur ?? channel.now?.next;
    return TvFocusable(
      outline: true,
      autofocus: autofocus,
      onSelect: onSelect,
      builder: (_, f) => Container(
        width: RowCardWidth.of(context) ?? 336,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: 172,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(fit: StackFit.expand, children: [
                NetImage(slot?.showPoster ?? channel.logo,
                    asset: slot?.showPoster == null ? channel.assetLogo : null,
                    fit: slot?.showPoster == null ? BoxFit.contain : BoxFit.cover),
                if (playing)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3)),
                      child: const Text('• EN LECTURE', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: SizedBox(
                    width: 84,
                    height: 34,
                    child: NetImage(channel.logo,
                        asset: channel.assetLogo,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomRight,
                        placeholder: const SizedBox.shrink()),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Text(slot?.showTitle ?? channel.name,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 25)),
          const SizedBox(height: 20),
          _Bar(progress: cur != null ? cur.progressAt(now) : 0, active: f || playing),
        ]),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.progress, required this.active});
  final double progress;
  final bool active;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 7,
          child: Stack(children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF2A3A32))),
            FractionallySizedBox(
              widthFactor: progress,
              child: ColoredBox(color: active ? AppColors.accent : const Color(0xFF8D9690)),
            ),
          ]),
        ),
      );
}
