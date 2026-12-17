import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/resume_store.dart';
import '../../services/settings.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/cards.dart';
import '../widgets/chrome.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'video_screen.dart';

/// Fiche émission : visuel, description, épisodes (vidéos pour la TV, audios pour la radio).
class ShowScreen extends StatelessWidget {
  const ShowScreen({super.key, required this.slug, this.preview, this.promo = false});
  final String slug;
  final Show? preview;

  /// Ouvert depuis « Promo d'antenne » : toujours la page affiche.
  final bool promo;

  @override
  Widget build(BuildContext context) {
    return SubPage(
      okLabel: 'Lire le programme',
      child: AsyncView<Show>(
        loading: const SkeletonPage(),
        // Fiche complète (la liste renvoie une description tronquée) ; repli sur l'aperçu.
        load: () async {
          try {
            return await api.show(slug);
          } catch (_) {
            if (preview != null) return preview!;
            rethrow;
          }
        },
        builder: (context, show) => show.isRadio ? _ShowBody(show: show) : _TvShowBody(show: show, promo: promo),
      ),
    );
  }
}

class _ShowBody extends StatelessWidget {
  const _ShowBody({required this.show});
  final Show show;

  @override
  Widget build(BuildContext context) {
    final schedule = show.schedules.isNotEmpty ? show.schedules.first : null;
    return Stack(children: [
      Positioned(
        right: 0,
        top: 0,
        width: 1150,
        height: 650,
        child: ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            colors: [Colors.transparent, Colors.black],
            stops: [0, .45],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: Opacity(opacity: .55, child: NetImage(show.landscapeImage)),
        ),
      ),
      SectionScroll(
        padding: const EdgeInsets.fromLTRB(0, 90, 0, 140),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
            child: SizedBox(
              width: 900,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  [show.channel?.name, if (show.categories.isNotEmpty) show.categories.first.name]
                      .whereType<String>()
                      .join(' · '),
                  style: AppText.kicker,
                ),
                const SizedBox(height: 16),
                Text(show.title, style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w400, height: 1.1)),
                if (show.description != null) ...[
                  const SizedBox(height: 20),
                  Text(htmlToText(show.description),
                      maxLines: 4, overflow: TextOverflow.ellipsis, style: AppText.sectionSubtitle),
                ],
                if (schedule != null && schedule.starts != null) ...[
                  const SizedBox(height: 20),
                  Text(
                    '${schedule.days.map(_day).join(', ').toUpperCase()} · ${schedule.starts}${schedule.ends != null ? ' – ${schedule.ends}' : ''}',
                    style: AppText.kicker,
                  ),
                ],
                const SizedBox(height: 36),
                if (show.channel != null)
                  RowFocusTrap(
                      remember: false,
                      child: PillButton(
                        label: show.isRadio ? 'ÉCOUTER LE DIRECT' : 'REGARDER LE DIRECT',
                        icon: Icons.play_arrow_rounded,
                        onSelect: () => Go.channelSlug(context, show.channel!.slug,
                            channelName: show.channel!.name, artwork: show.logo, radio: show.isRadio),
                      )),
              ]),
            ),
          ),
          const SizedBox(height: 60),
          RevealScope(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Design.gutter),
                child: SectionHeader('Épisodes'),
              ),
              show.isRadio ? _AudioEpisodes(show: show) : _VideoEpisodes(show: show),
            ]),
          ),
        ]),
      ),
    ]);
  }

  static String _day(String d) =>
      const {'mon': 'lun', 'tue': 'mar', 'wed': 'mer', 'thu': 'jeu', 'fri': 'ven', 'sat': 'sam', 'sun': 'dim'}[d] ?? d;
}

/// Fiche programme TV : rubrique, titre, infos, description, « Reprendre à … » /
/// « Depuis le début », visuel à droite, puis « Autres éditions ».
/// Les épisodes se lancent directement dans le lecteur.
class _TvShowBody extends StatefulWidget {
  const _TvShowBody({required this.show, this.promo = false});
  final Show show;
  final bool promo;

  @override
  State<_TvShowBody> createState() => _TvShowBodyState();
}

class _TvShowBodyState extends State<_TvShowBody> {
  List<Video>? _episodes;
  Object? _error;
  ResumeEntry? _resume;
  Video? _current;

  Show get show => widget.show;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await api.videos(show: show.slug, limit: 40);
      _episodes = p.items;
    } catch (e) {
      _error = e;
    }
    await _pickCurrent();
  }

  /// Épisode mis en avant : le dernier commencé (reprise), sinon le plus récent.
  Future<void> _pickCurrent() async {
    final eps = _episodes ?? const <Video>[];
    ResumeEntry? resume;
    Video? current;
    if (AppSettings.instance.resume.value) {
      for (final e in await ResumeStore.all()) {
        final match = eps.where((v) => v.slug == e.slug);
        if (match.isNotEmpty) {
          resume = e;
          current = match.first;
          break;
        }
      }
    }
    current ??= eps.isNotEmpty ? eps.first : null;
    if (!mounted) return;
    setState(() {
      _resume = resume;
      _current = current;
    });
  }

  Future<void> _play(Video v, {int? startAt}) async {
    await Go.video(context, v, startAt: startAt);
    await _pickCurrent();
  }

  Future<void> _playEpisode(Video v) async {
    final r = AppSettings.instance.resume.value ? await ResumeStore.get(v.slug) : null;
    if (!mounted) return;
    await _play(v, startAt: r?.position);
  }

  @override
  Widget build(BuildContext context) {
    final cur = _current;
    final r = _resume;
    final category = show.categories.isNotEmpty ? show.categories.first.name : null;
    final meta = [
      if (cur != null) formatDuration(cur.duration),
      'Français',
      'HD',
      'Tout public',
    ].where((s) => s.isNotEmpty).toList();
    final description = htmlToText(show.description ?? cur?.description);
    final others = (_episodes ?? const <Video>[]).where((v) => v.slug != cur?.slug).toList();
    final loading = _episodes == null && _error == null;
    // Promo sans vidéo (annonce, événement, actualité) : présentation « affiche ».
    if (!loading && (cur == null || widget.promo)) {
      return _PosterBody(
        show: show,
        current: cur,
        resume: r,
        episodes: _episodes ?? const [],
        onPlay: _play,
        onEpisode: _playEpisode,
      );
    }
    return SectionScroll(
      padding: const EdgeInsets.fromLTRB(0, 70, 0, 120),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RevealScope(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Design.gutter - 11),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 12),
                  Text(
                    [show.channel?.name, category].whereType<String>().join('  /  ').toUpperCase(),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 26),
                  Text(show.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w500, height: 1.1)),
                  const SizedBox(height: 22),
                  Text(meta.join('   •   '), style: const TextStyle(fontSize: 26, color: AppColors.textMuted)),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 30),
                    Text(description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 28, color: AppColors.textDim, height: 1.45)),
                  ],
                  const SizedBox(height: 40),
                  if (loading)
                    const Shimmer(
                      child: Row(children: [
                        SkeletonBox(width: 300, height: 72, radius: 8),
                        SizedBox(width: 26),
                        SkeletonBox(width: 280, height: 72, radius: 8),
                      ]),
                    )
                  else
                    RowFocusTrap(
                      remember: false,
                      child: Row(children: [
                        if (cur != null) ...[
                          _ShowAction(
                            autofocus: true,
                            icon: Icons.play_arrow_outlined,
                            label: r != null ? 'Reprendre à ${clock(Duration(seconds: r.position))}' : 'Lecture',
                            onSelect: () => _play(cur, startAt: r?.position),
                          ),
                          const SizedBox(width: 26),
                          _ShowAction(
                            icon: Icons.replay_rounded,
                            label: 'Depuis le début',
                            onSelect: () => _play(cur),
                          ),
                        ],
                        if (cur == null && show.channel != null)
                          _ShowAction(
                            autofocus: true,
                            icon: Icons.live_tv_rounded,
                            label: 'Regarder le direct',
                            onSelect: () => Go.channelSlug(context, show.channel!.slug,
                                channelName: show.channel!.name, artwork: show.logo),
                          ),
                      ]),
                    ),
                  if (r != null) ...[
                    const SizedBox(height: 36),
                    SizedBox(width: 776, child: ThinProgress(r.progress, height: 4)),
                  ],
                ]),
              ),
              const SizedBox(width: 60),
              Container(
                width: 864,
                height: 486,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0x33FFFFFF), width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: cur?.thumbnail != null ? NetImage(cur!.thumbnail) : PosterImage(show.landscapeImage),
                ),
              ),
            ]),
          ),
        ),
        if (others.isNotEmpty)
          RevealScope(
            child: Padding(
              padding: const EdgeInsets.only(top: 34),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: Design.gutter - 11),
                  child: SectionHeader('Autres éditions'),
                ),
                HRow(
                  height: 370,
                  padding: const EdgeInsets.symmetric(horizontal: Design.gutter - 15),
                  spacing: 14,
                  perScreen: 4,
                  children: [
                    for (final o in others)
                      LandscapeCard(
                        width: 414,
                        title: o.title,
                        image: o.thumbnail,
                        onSelect: () => _playEpisode(o),
                      ),
                  ],
                ),
              ]),
            ),
          ),
        if (_error != null && cur == null)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: EmptyPanel('Aucun épisode disponible pour le moment.'),
          ),
      ]),
    );
  }
}

/// Promo d'antenne sans épisode : affiche entière (jamais rognée), titre,
/// horaires de diffusion et description complète, comme un article.
class _PosterBody extends StatelessWidget {
  const _PosterBody({
    required this.show,
    this.current,
    this.resume,
    this.episodes = const [],
    this.onPlay,
    this.onEpisode,
  });
  final Show show;
  final Video? current;
  final ResumeEntry? resume;
  final List<Video> episodes;
  final Future<void> Function(Video v, {int? startAt})? onPlay;
  final Future<void> Function(Video v)? onEpisode;

  static const _dayNames = {
    'mon': 'lundi',
    'tue': 'mardi',
    'wed': 'mercredi',
    'thu': 'jeudi',
    'fri': 'vendredi',
    'sat': 'samedi',
    'sun': 'dimanche',
  };

  String? _when() {
    if (show.schedules.isEmpty) return null;
    final s = show.schedules.first;
    final days = s.days.length == 7
        ? 'Tous les jours'
        : s.days.length == 5 && !s.days.contains('sat') && !s.days.contains('sun')
            ? 'Du lundi au vendredi'
            : s.days.map((d) => _dayNames[d] ?? d).join(', ');
    final hours = [s.starts, s.ends].whereType<String>().join(' – ');
    final d = days.isEmpty ? '' : days[0].toUpperCase() + days.substring(1);
    return [d, hours].where((x) => x.isNotEmpty).join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    final category = show.categories.isNotEmpty ? show.categories.first.name : null;
    var description = htmlToText(show.description);
    if (description.trim().toLowerCase() == show.title.trim().toLowerCase()) description = '';
    final when = _when();
    final cur = current;
    final r = resume;
    return SectionScroll(
      padding: const EdgeInsets.fromLTRB(0, 70, 0, 120),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RevealScope(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Design.gutter - 11),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 12),
                  Row(children: [
                    if (show.airingNow) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(4)),
                        child: const Text('EN DIRECT',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1)),
                      ),
                      const SizedBox(width: 16),
                    ],
                    Flexible(
                      child: Text(
                        [show.channel?.name, category].whereType<String>().join('  /  ').toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 26),
                  Text(show.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w500, height: 1.12)),
                  if (when != null) ...[
                    const SizedBox(height: 22),
                    Row(children: [
                      const Icon(Icons.schedule_rounded, size: 28, color: AppColors.focus),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(when,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 26, color: AppColors.textMuted)),
                      ),
                    ]),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 30),
                    Text(description,
                        maxLines: 9,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 28, color: AppColors.textDim, height: 1.5)),
                  ],
                  const SizedBox(height: 40),
                  if (show.channel != null || cur != null)
                    RowFocusTrap(
                      remember: false,
                      child: Row(children: [
                        if (cur != null) ...[
                          _ShowAction(
                            autofocus: true,
                            icon: Icons.play_arrow_outlined,
                            label: r != null ? 'Reprendre à ${clock(Duration(seconds: r.position))}' : 'Lecture',
                            onSelect: () => onPlay?.call(cur, startAt: r?.position),
                          ),
                          if (show.channel != null) const SizedBox(width: 26),
                        ],
                        if (show.channel != null)
                          _ShowAction(
                            autofocus: cur == null,
                            icon: Icons.live_tv_rounded,
                            label: show.airingNow ? 'Regarder en direct' : 'Regarder ${show.channel!.name}',
                            onSelect: () => Go.channelSlug(context, show.channel!.slug,
                                channelName: show.channel!.name, artwork: show.logo),
                          ),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(width: 60),
              Container(
                width: 760,
                height: 760,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0x33FFFFFF), width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: PosterImage(show.poster ?? show.landscapeImage),
                ),
              ),
            ]),
          ),
        ),
        if (episodes.isNotEmpty)
          RevealScope(
            child: Padding(
              padding: const EdgeInsets.only(top: 34),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: Design.gutter - 11),
                  child: SectionHeader('Vidéos'),
                ),
                HRow(
                  height: 370,
                  padding: const EdgeInsets.symmetric(horizontal: Design.gutter - 15),
                  spacing: 14,
                  perScreen: 4,
                  children: [
                    for (final o in episodes)
                      LandscapeCard(
                        width: 414,
                        title: o.title,
                        image: o.thumbnail,
                        onSelect: () => onEpisode?.call(o),
                      ),
                  ],
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _ShowAction extends StatelessWidget {
  const _ShowAction({required this.icon, required this.label, required this.onSelect, this.autofocus = false});
  final IconData icon;
  final String label;
  final VoidCallback onSelect;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        autofocus: autofocus,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 30),
          decoration: BoxDecoration(
            color: f ? const Color(0xFF0A0F0C) : const Color(0xFF13211A),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 34),
            const SizedBox(width: 14),
            Text(label, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w500)),
          ]),
        ),
      );
}

class _VideoEpisodes extends StatelessWidget {
  const _VideoEpisodes({required this.show});
  final Show show;

  @override
  Widget build(BuildContext context) => AsyncView<Paged<Video>>(
        load: () => api.videos(show: show.slug, limit: 40),
        isEmpty: (p) => p.items.isEmpty,
        empty: const EmptyPanel('Aucun épisode disponible pour le moment.'),
        builder: (context, p) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
          child: Wrap(spacing: 30, runSpacing: 30, children: [
            for (var i = 0; i < p.items.length; i++)
              LandscapeCard(
                autofocus: i == 0,
                width: 400,
                title: p.items[i].title,
                image: p.items[i].thumbnail,
                meta: [formatDuration(p.items[i].duration), frenchDate(p.items[i].publishedAt)]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                onSelect: () => VideoScreen.open(context, p.items[i]),
              ),
          ]),
        ),
      );
}

class _AudioEpisodes extends StatelessWidget {
  const _AudioEpisodes({required this.show});
  final Show show;

  @override
  Widget build(BuildContext context) => AsyncView<Paged<Audio>>(
        load: () => api.audios(show: show.slug, limit: 40),
        isEmpty: (p) => p.items.isEmpty,
        empty: const EmptyPanel('Aucun épisode disponible pour le moment.'),
        builder: (context, p) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: Design.gutter),
          child: Wrap(spacing: 30, runSpacing: 30, children: [
            for (final a in p.items)
              SquareCard(
                title: a.title,
                image: a.thumbnail,
                meta: frenchDate(a.publishedAt),
                size: 260,
                onSelect: () => Go.audio(context, a),
              ),
          ]),
        ),
      );
}

/// Lecture d'une actualité (contenu HTML converti en texte).
class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key, required this.news});
  final News news;

  @override
  Widget build(BuildContext context) {
    return SubPage(
      okLabel: 'Défiler',
      child: AsyncView<News>(
        loading: const SkeletonPage(visual: false, padding: EdgeInsets.fromLTRB(160, 90, 160, 0)),
        load: () => api.newsItem(news.slug),
        builder: (context, n) => _NewsBody(news: n),
      ),
    );
  }
}

class _NewsBody extends StatefulWidget {
  const _NewsBody({required this.news});
  final News news;

  @override
  State<_NewsBody> createState() => _NewsBodyState();
}

class _NewsBodyState extends State<_NewsBody> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _by(double dy) => _scroll.animateTo(
        (_scroll.offset + dy).clamp(0, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    final n = widget.news;
    // Le texte est lu au D-pad : ↑/↓ font défiler l'article.
    return Focus(
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is KeyUpEvent) return KeyEventResult.ignored;
        final k = e.logicalKey.keyLabel;
        if (k == 'Arrow Down' || k == 'Select' || k == 'Enter') {
          _by(300);
          return KeyEventResult.handled;
        }
        if (k == 'Arrow Up') {
          _by(-300);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(Design.gutter, 90, Design.gutter, 160),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                [if (n.categories.isNotEmpty) n.categories.first.name.toUpperCase(), frenchDate(n.publishedAt)]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                style: AppText.kicker,
              ),
              const SizedBox(height: 18),
              Text(n.title, style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w400, height: 1.15)),
              const SizedBox(height: 30),
              Text(
                htmlToText(n.content ?? n.excerpt),
                style: const TextStyle(fontSize: 28, height: 1.6, color: AppColors.textDim),
              ),
            ]),
          ),
          if (n.image != null) ...[
            const SizedBox(width: 60),
            Expanded(flex: 2, child: AspectRatio(aspectRatio: 4 / 3, child: NetImage(n.image))),
          ],
        ]),
      ),
    );
  }
}
