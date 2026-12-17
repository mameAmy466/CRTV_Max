import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../services/radio_player.dart';
import '../logos.dart';
import '../theme.dart';
import '../widgets/chrome.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'shell.dart';

/// « Replay Radio » : lecteur audio intégré, derniers épisodes, podcasts et
/// émissions par catégorie (pas de directs : ils sont dans l'onglet Direct).
class AudiosScreen extends StatefulWidget {
  const AudiosScreen({super.key});

  @override
  State<AudiosScreen> createState() => _AudiosScreenState();
}

class _AudiosScreenState extends State<AudiosScreen> {
  late final Future<(List<Channel>, List<Audio>)> _future = _load();
  late final Future<List<_AudioCategory>> _categories = _loadCategories();
  late final Future<List<Audio>> _podcasts = _loadPodcasts();

  static Future<List<Audio>> _loadPodcasts() async {
    final res = await Future.wait([
      for (final o in const ['upload', 'external'])
        api.audios(origin: o, limit: 50).then((p) => p.items).catchError((Object _) => const <Audio>[]),
    ]);
    return [...res[0], ...res[1]]
      ..sort((a, b) => (b.publishedAt ?? DateTime(0)).compareTo(a.publishedAt ?? DateTime(0)));
  }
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
    final audios = (await api.audios(origin: 'record', limit: 30)).items;
    if (mounted && audios.isNotEmpty) {
      setState(() => _preview = RadioTrack.audio(audios.first, _channelOf(channels, audios.first)));
    }
    return (channels, audios);
  }

  /// Audios regroupés par catégorie : l'API ne filtre pas les audios par catégorie,
  /// on passe donc par les émissions radio (chacune a sa catégorie) et leurs épisodes.
  static Future<List<_AudioCategory>> _loadCategories() async {
    final shows = (await api.shows(kind: 'radio', limit: 100)).items;
    var order = const <Category>[];
    try {
      order = await api.categories(has: 'audios');
    } catch (_) {}
    final pages = await Future.wait(shows.map((s) => api
        .audios(show: s.slug, origin: 'record', limit: 30)
        .catchError((Object _) => const Paged<Audio>(<Audio>[], null))));
    final groups = <String, _AudioCategory>{};
    for (var i = 0; i < shows.length; i++) {
      if (pages[i].items.isEmpty) continue;
      final cat = shows[i].categories.isNotEmpty ? shows[i].categories.first : null;
      final key = cat?.slug ?? 'autres';
      final g = groups.putIfAbsent(key, () => _AudioCategory(key, _niceName(cat?.name ?? 'Autres')));
      g.shows.add((shows[i], pages[i]));
    }
    int rank(String slug) {
      final i = order.indexWhere((c) => c.slug == slug);
      return i < 0 ? 999 : i;
    }

    return groups.values.toList()..sort((a, b) => rank(a.slug).compareTo(rank(b.slug)));
  }

  /// « ACTU & POLITIQUE » → « Actu & politique ».
  static String _niceName(String n) {
    final t = n.trim().toLowerCase();
    return t.isEmpty ? n : t[0].toUpperCase() + t.substring(1);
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
                    const Text('Les émissions et podcasts de la radio CRTV.',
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
              // Podcasts (audios publiés hors antenne), affichés s'il y en a.
              FutureBuilder<List<Audio>>(
                future: _podcasts,
                builder: (context, ps) {
                  final list = ps.data ?? const <Audio>[];
                  if (list.isEmpty) return const SizedBox.shrink();
                  return RevealScope(
                    alignment: 0,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 50),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: Design.gutter),
                          child: SectionHeader('Podcasts'),
                        ),
                        HRow(
                          height: 270,
                          spacing: 25,
                          perScreen: 4,
                          children: [
                            for (final a in list)
                              _AudioTile(
                                title: a.title,
                                logo: _channelOf(channels, a)?.logo,
                                assetLogo: Logos.forChannel(a.channel?.slug, a.channel?.name),
                                channelName: a.channel?.name ?? 'Podcast',
                                active: _track?.id == 'a:${a.slug}',
                                onSelect: () => _play(RadioTrack.audio(a, _channelOf(channels, a))),
                              ),
                          ],
                        ),
                      ]),
                    ),
                  );
                },
              ),
              // Une rangée par catégorie, avec tous ses épisodes.
              FutureBuilder<List<_AudioCategory>>(
                future: _categories,
                builder: (context, cs) {
                  if (cs.hasError) return const SizedBox.shrink();
                  if (!cs.hasData) {
                    return const Padding(
                      padding: EdgeInsets.only(top: 50),
                      child: SkeletonRow(cardWidth: 405, cardHeight: 268, count: 4),
                    );
                  }
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final cat in cs.data!)
                      RevealScope(
                        alignment: 0,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 50),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
                              child: SectionHeader(cat.name,
                                  subtitle: '${cat.shows.length} émission${cat.shows.length > 1 ? 's' : ''}'),
                            ),
                            HRow(
                              height: 270,
                              spacing: 25,
                              perScreen: 4,
                              children: [
                                for (final a in cat.latest)
                                  _AudioTile(
                                    title: a.title,
                                    logo: _channelOf(channels, a)?.logo,
                                    assetLogo: Logos.forChannel(a.channel?.slug, a.channel?.name),
                                    channelName: a.channel?.name ?? '',
                                    active: _track?.id == 'a:${a.slug}',
                                    onSelect: () => _play(RadioTrack.audio(a, _channelOf(channels, a))),
                                  ),
                                _SeeAllTile(
                                  onSelect: () => Navigator.of(context).push(MaterialPageRoute(
                                      builder: (_) => AudioCategoryScreen(category: cat, channels: channels))),
                                ),
                              ],
                            ),
                          ]),
                        ),
                      ),
                  ]);
                },
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _AudioCategory {
  _AudioCategory(this.slug, this.name);
  final String slug;
  final String name;

  /// Émissions de la catégorie avec leur première page d'épisodes.
  final List<(Show, Paged<Audio>)> shows = [];

  /// Les 20 épisodes les plus récents, toutes émissions confondues.
  List<Audio> get latest {
    final all = [for (final (_, p) in shows) ...p.items]
      ..sort((a, b) => (b.publishedAt ?? DateTime(0)).compareTo(a.publishedAt ?? DateTime(0)));
    return all.take(20).toList();
  }
}

/// Dernière carte d'une rangée de catégorie : ouvre la catégorie complète.
class _SeeAllTile extends StatelessWidget {
  const _SeeAllTile({required this.onSelect});
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 260,
          height: 268,
          decoration: BoxDecoration(
            color: f ? AppColors.cardFocused : AppColors.card,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.grid_view_rounded, size: 56, color: f ? AppColors.focus : AppColors.textDim),
            const SizedBox(height: 18),
            const Text('Tout voir', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w500)),
          ]),
        ),
      );
}

/// Catégorie audio complète : une rangée par émission avec tous ses épisodes,
/// chargés au fur et à mesure qu'on avance dans la rangée.
class AudioCategoryScreen extends StatelessWidget {
  const AudioCategoryScreen({super.key, required this.category, required this.channels});
  final _AudioCategory category;
  final List<Channel> channels;

  @override
  Widget build(BuildContext context) => SubPage(
        okLabel: 'Écouter',
        child: SectionScroll(
          padding: const EdgeInsets.only(top: 70, bottom: 120),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
              child: Text(category.name, style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w400)),
            ),
            for (final (i, (show, page)) in category.shows.indexed)
              RevealScope(
                alignment: 0,
                child: Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 30 : 50),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
                      child: SectionHeader(show.title, subtitle: show.channel?.name),
                    ),
                    _PagedAudioRow(show: show, first: page, channels: channels, autofocus: i == 0),
                  ]),
                ),
              ),
          ]),
        ),
      );
}

class _PagedAudioRow extends StatefulWidget {
  const _PagedAudioRow({required this.show, required this.first, required this.channels, this.autofocus = false});
  final bool autofocus;
  final Show show;
  final Paged<Audio> first;
  final List<Channel> channels;

  @override
  State<_PagedAudioRow> createState() => _PagedAudioRowState();
}

class _PagedAudioRowState extends State<_PagedAudioRow> {
  late final List<Audio> _items = [...widget.first.items];
  late String? _cursor = widget.first.nextCursor;
  bool _loading = false;
  final _player = RadioPlayer.instance;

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
    _player.removeListener(_onPlayer);
    super.dispose();
  }

  /// Page suivante quand le focus approche de la fin de la rangée.
  Future<void> _more() async {
    if (_loading || _cursor == null) return;
    _loading = true;
    try {
      final p = await api.audios(show: widget.show.slug, origin: 'record', limit: 30, cursor: _cursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.items);
        _cursor = p.nextCursor;
      });
    } catch (_) {
    } finally {
      _loading = false;
    }
  }

  Channel? _channelOf(Audio a) {
    for (final c in widget.channels) {
      if (c.slug == a.channel?.slug) return c;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => HRow(
        height: 270,
        spacing: 25,
        perScreen: 4,
        children: [
          for (final (i, a) in _items.indexed)
            _AudioTile(
              title: a.title,
              logo: _channelOf(a)?.logo,
              assetLogo: Logos.forChannel(a.channel?.slug, a.channel?.name),
              channelName: a.channel?.name ?? '',
              active: _player.track?.id == 'a:${a.slug}',
              onFocus: i >= _items.length - 6 ? _more : null,
              autofocus: widget.autofocus && i == 0,
              onSelect: () => _player.play(RadioTrack.audio(a, _channelOf(a))),
            ),
        ],
      );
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
    this.onFocus,
    this.autofocus = false,
  });

  final VoidCallback? onFocus;
  final bool autofocus;
  final String title;
  final String? logo;
  final String? assetLogo;
  final String channelName;
  final VoidCallback onSelect;
  final bool active;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        autofocus: autofocus,
        onSelect: onSelect,
        onFocus: onFocus,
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
