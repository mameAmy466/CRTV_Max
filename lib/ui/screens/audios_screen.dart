import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../services/radio_player.dart';
import '../logos.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'shell.dart';

/// « Replay Radio » : lecteur audio intégré + derniers épisodes et directs radio.
class AudiosScreen extends StatefulWidget {
  const AudiosScreen({super.key});

  @override
  State<AudiosScreen> createState() => _AudiosScreenState();
}

class _AudiosScreenState extends State<AudiosScreen> {
  late final Future<(List<Channel>, List<Audio>)> _future = _load();
  final _player = RadioPlayer.instance;

  /// Piste affichée tant que rien n'est en lecture (dernier épisode).
  RadioTrack? _preview;

  RadioTrack? get _track => _player.track ?? _preview;

  @override
  void initState() {
    super.initState();
    _player.addListener(_onPlayer);
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    // La lecture continue hors de l'onglet (mini-barre en bas de l'écran).
    _player.removeListener(_onPlayer);
    super.dispose();
  }

  Future<(List<Channel>, List<Audio>)> _load() async {
    final radios = AppData.channels.where((c) => c.isRadio).toList();
    final channels = radios.isNotEmpty ? radios : await api.channels(kind: ['radio'], includeNow: true);
    final audios = (await api.audios(limit: 30)).items;
    if (mounted && audios.isNotEmpty) {
      setState(() => _preview = RadioTrack.audio(audios.first, _channelOf(channels, audios.first)));
    }
    return (channels, audios);
  }

  Channel? _channelOf(List<Channel> channels, Audio a) {
    for (final c in channels) {
      if (c.slug == a.channel?.slug) return c;
    }
    return null;
  }

  void _play(RadioTrack t) => _player.play(t);

  void _toggle() {
    if (_player.track == null) {
      if (_preview != null) _player.play(_preview!);
      return;
    }
    _player.toggle();
  }

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: FutureBuilder<(List<Channel>, List<Audio>)>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return const ErrorPanel(message: 'Impossible de charger les audios.');
          if (!snap.hasData) return const SkeletonPage(visual: false, padding: EdgeInsets.fromLTRB(107, 10, 0, 0));
          final (channels, audios) = snap.data!;
          final playing = _player.playing;
          return SectionScroll(
            padding: const EdgeInsets.only(top: 6, bottom: 130),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RevealScope(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Replay Radio', style: TextStyle(fontSize: 58, fontWeight: FontWeight.w400)),
                    const SizedBox(height: 6),
                    const Text('Vos stations CRTV, partout au Cameroun.',
                        style: TextStyle(fontSize: 22, color: AppColors.textDim)),
                    const SizedBox(height: 22),
                    if (_track != null)
                      _NowPlaying(
                        track: _track!,
                        playing: playing,
                        loading: _player.track != null && _player.loading,
                        error: _player.track != null ? _player.error : null,
                        onToggle: _toggle,
                      ),
                  ]),
                ),
              ),
              if (audios.isNotEmpty)
                // Pas de RevealScope : défilement minimal pour garder le lecteur visible.
                KeyedSubtree(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 30),
                    child: HRow(
                      height: 270,
                      spacing: 25,
                      perScreen: 4,
                      children: [
                        for (final a in audios)
                          _AudioTile(
                            title: a.title,
                            logo: _channelOf(channels, a)?.logo,
                            assetLogo: Logos.forChannel(a.channel?.slug, a.channel?.name),
                            channelName: a.channel?.name ?? '',
                            active: _track?.id == 'a:${a.slug}',
                            onSelect: () => _play(RadioTrack.audio(a, _channelOf(channels, a))),
                          ),
                      ],
                    ),
                  ),
                ),
              if (channels.isNotEmpty)
                RevealScope(
                  alignment: 0,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 50),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: Design.gutter),
                        child: SectionHeader('Radios en direct'),
                      ),
                      HRow(
                        height: 270,
                        spacing: 25,
                        perScreen: 4,
                        children: [
                          for (final c in channels)
                            _AudioTile(
                              title: c.now?.current?.showTitle ?? c.name,
                              logo: c.logo,
                              assetLogo: c.assetLogo,
                              channelName: c.name,
                              live: true,
                              active: _track?.id == 'l:${c.slug}',
                              onSelect: () => _play(RadioTrack.live(c)),
                            ),
                        ],
                      ),
                    ]),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({
    required this.track,
    required this.playing,
    required this.loading,
    required this.onToggle,
    this.error,
  });

  final RadioTrack track;
  final bool playing;
  final bool loading;
  final String? error;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 366,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF12241B),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _RingsPainter())),
        Padding(
          padding: const EdgeInsets.fromLTRB(92, 48, 60, 48),
          child: Row(children: [
            Container(
              width: 186,
              color: const Color(0xFF2B2A2A),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(12),
              child: NetImage(track.logo ?? track.artwork,
                  asset: track.assetLogo, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
            ),
            const SizedBox(width: 40),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(track.channelName.toUpperCase(),
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w400, color: AppColors.focus)),
                    const SizedBox(height: 8),
                    Text(track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w400)),
                    const SizedBox(height: 6),
                    if (track.subtitle != null)
                      Text(track.subtitle!, style: const TextStyle(fontSize: 28, color: AppColors.textMuted)),
                    const SizedBox(height: 30),
                    RowFocusTrap(
                      remember: false,
                      child: Row(children: [
                        TvFocusable(
                          outline: true,
                          onSelect: onToggle,
                          builder: (_, f) => AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            height: 86,
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            decoration: BoxDecoration(
                              color: f ? const Color(0xFF0A120E) : const Color(0xFF1A3125),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              loading
                                  ? const SizedBox(
                                      width: 30,
                                      height: 30,
                                      child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.focus))
                                  : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 40),
                              const SizedBox(width: 22),
                              Text(playing ? 'Pause' : 'Écouter',
                                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500)),
                              const SizedBox(width: 8),
                            ]),
                          ),
                        ),
                        const SizedBox(width: 64),
                        Text(
                          error ??
                              (playing
                                  ? (track.live ? 'Direct en cours' : 'Audio en cours')
                                  : (loading ? 'Chargement…' : '')),
                          style: const TextStyle(fontSize: 28, color: AppColors.accent),
                        ),
                      ]),
                    ),
                  ]),
            ),
            SizedBox(width: 340, height: 70, child: _Waveform(active: playing)),
          ]),
        ),
      ]),
    );
  }
}

/// Barres animées type égaliseur.
class _Waveform extends StatefulWidget {
  const _Waveform({required this.active});
  final bool active;

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _WavePainter(widget.active ? _c.value : 0, widget.active)),
      );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.t, this.active);
  final double t;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 36;
    final w = size.width / n;
    for (var i = 0; i < n; i++) {
      final base = (math.sin(i * .9) * .5 + .5) * .6 + .25;
      final wobble = active ? math.sin(t * math.pi * 2 * 2 + i * .7).abs() * .5 + .5 : .35;
      final h = size.height * base * wobble;
      final p = Paint()
        ..color = i < n * .6 ? AppColors.accent : Colors.white
        ..strokeWidth = w * .45
        ..strokeCap = StrokeCap.round;
      final x = i * w + w / 2;
      canvas.drawLine(Offset(x, size.height / 2 - h / 2), Offset(x, size.height / 2 + h / 2), p);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.t != t || old.active != active;
}

class _RingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 40
      ..color = const Color(0x0F28C76F);
    final c = Offset(size.width * .82, size.height * .55);
    canvas.drawOval(Rect.fromCenter(center: c, width: 520, height: 300), p);
    canvas.drawOval(Rect.fromCenter(center: c, width: 820, height: 520), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AudioTile extends StatelessWidget {
  const _AudioTile({
    required this.title,
    required this.logo,
    this.assetLogo,
    required this.channelName,
    required this.onSelect,
    this.active = false,
    this.live = false,
  });

  final String title;
  final String? logo;
  final String? assetLogo;
  final String channelName;
  final VoidCallback onSelect;
  final bool active;
  final bool live;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: RowCardWidth.of(context) ?? 482,
          height: 268,
          padding: const EdgeInsets.fromLTRB(26, 14, 26, 26),
          decoration: BoxDecoration(
            color: f ? AppColors.cardFocused : AppColors.card,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 150,
                height: 66,
                child: NetImage(logo,
                    asset: assetLogo,
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    placeholder: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(channelName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400)),
                    )),
              ),
              const Spacer(),
              if (live)
                const Padding(
                  padding: EdgeInsets.only(top: 18, right: 14),
                  child: Text('● DIRECT',
                      style: TextStyle(color: AppColors.accent, fontSize: 18, fontWeight: FontWeight.w400)),
                ),
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(shape: BoxShape.circle, color: f ? AppColors.focus : const Color(0xFFD9DDDB)),
                child: Icon(active ? Icons.graphic_eq_rounded : Icons.mic_none_rounded,
                    size: 40, color: const Color(0xFF263029)),
              ),
            ]),
            const Spacer(),
            Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w400, height: 1.45)),
          ]),
        ),
      );
}
