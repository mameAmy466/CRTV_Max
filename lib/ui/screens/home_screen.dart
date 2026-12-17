import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'promo_screen.dart';
import 'shell.dart';
import 'video_screen.dart';

/// Accueil : à la une (direct), directs TV, actualités, pub + replays,
/// capsules vidéo et promos d'antenne.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();
  late Future<List<Channel>> _channels = _loadChannels();
  Timer? _refresh;
  double _offset = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final o = _scroll.offset.clamp(0.0, 700.0);
      if ((o - _offset).abs() > 4) setState(() => _offset = o);
    });
    // Rafraîchit le « maintenant / ensuite » chaque minute.
    _refresh = Timer.periodic(const Duration(minutes: 1), (_) {
      setState(() => _channels = _loadChannels(force: true));
    });
  }

  Future<List<Channel>> _loadChannels({bool force = false}) async {
    if (!force && AppData.channels.isNotEmpty) return AppData.channels;
    if (force) api.clearCache();
    final list = await api.channels(includeNow: true);
    AppData.channels = list;
    return list;
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Channel>>(
      future: _channels,
      initialData: AppData.channels.isEmpty ? null : AppData.channels,
      builder: (context, snap) {
        final channels = snap.data ?? const <Channel>[];
        final featured = _pickFeatured(channels);
        return Stack(children: [
          if (featured != null)
            Positioned(
              right: 0,
              top: 0,
              width: 1350,
              height: 760,
              child: Opacity(
                opacity: (1 - _offset / 600).clamp(0.0, 1.0),
                child: _HeroBackdrop(slot: featured.now?.current ?? featured.now?.next),
              ),
            ),
          TabBody(
            top: 130,
            child: SectionScroll(
              controller: _scroll,
              padding: const EdgeInsets.only(top: 10, bottom: 140),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (snap.hasError && channels.isEmpty)
                  ErrorPanel(
                    message: 'Impossible de joindre le service CRTV.\nVérifiez votre connexion Internet.',
                    onRetry: () => setState(() => _channels = _loadChannels(force: true)),
                  ),
                // Chargement : squelette de l'écran d'accueil.
                if (channels.isEmpty && !snap.hasError)
                  const SkeletonPage(visual: false, padding: EdgeInsets.fromLTRB(120, 40, 0, 0)),
                if (featured != null) RevealScope(child: _Hero(channel: featured)),
                if (channels.isNotEmpty)
                  RevealScope(
                    // Premier écran : le direct à la une et « Les directs TV » tiennent ensemble.
                    child: _Section(
                      top: 22,
                      title: 'Les directs TV',
                      child: HRow(
                        height: 250,
                        children: [
                          for (final c in channels) LiveChannelCard(channel: c, onSelect: () => Go.channel(context, c)),
                        ],
                      ),
                    ),
                  ),
                const _NewsSection(),
                const _ReplaySection(),
                const _CapsulesSection(),
                const _PromoSection(),
              ]),
            ),
          ),
        ]);
      },
    );
  }

  /// La chaîne TV qui diffuse quelque chose en ce moment (sinon la première chaîne TV).
  Channel? _pickFeatured(List<Channel> channels) {
    final tv = channels.where((c) => !c.isRadio).toList();
    for (final c in tv) {
      if (c.now?.current != null) return c;
    }
    return tv.isNotEmpty ? tv.first : (channels.isNotEmpty ? channels.first : null);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle, this.top = 50});
  final String title;
  final double top;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Design.gutter + 13),
            child: SectionHeader(title, subtitle: subtitle),
          ),
          child,
        ]),
      );
}

class _HeroBackdrop extends StatelessWidget {
  const _HeroBackdrop({this.slot});
  final ScheduleSlot? slot;

  @override
  Widget build(BuildContext context) {
    if (slot?.showPoster == null) return const SizedBox.shrink();
    return FutureBuilder<Show>(
      future: api.show(slot!.showSlug),
      builder: (context, snap) {
        final img = snap.data?.landscapeImage ?? slot!.showPoster;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Colors.transparent, Colors.black],
            stops: [0, .5],
          ).createShader(r),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.transparent],
              stops: [.55, 1],
            ).createShader(r),
            child: Opacity(opacity: .45, child: NetImage(img, placeholder: const SizedBox.shrink())),
          ),
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.channel});
  final Channel channel;

  @override
  Widget build(BuildContext context) {
    final current = channel.now?.current;
    final slot = current ?? channel.now?.next;
    return FutureBuilder<Show?>(
      future: slot == null ? Future.value(null) : api.show(slot.showSlug).then<Show?>((s) => s).catchError((_) => null),
      builder: (context, snap) {
        final show = snap.data;
        final kicker = [
          channel.name,
          if (show != null && show.categories.isNotEmpty) '#${show.categories.first.name}',
        ].join(' · ');
        final description = htmlToText(show?.description).isNotEmpty
            ? htmlToText(show?.description)
            : current != null
                ? 'Suivez en direct ${slot!.showTitle} sur ${channel.name}.'
                : 'Regardez ${channel.name} en direct, où que vous soyez.';
        return Padding(
          padding: const EdgeInsets.fromLTRB(Design.gutter + 13, 20, 0, 0),
          child: SizedBox(
            width: 900,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (current != null) const LiveBadge() else _NextBadge(slot: slot),
                const SizedBox(width: 20),
                Text(kicker, style: const TextStyle(fontSize: 20, color: AppColors.textDim)),
              ]),
              const SizedBox(height: 20),
              Text(
                slot?.showTitle ?? channel.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 70, fontWeight: FontWeight.w400, height: 1.1),
              ),
              const SizedBox(height: 22),
              Text(description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 26, color: AppColors.textDim, height: 1.25)),
              if (slot != null) ...[
                const SizedBox(height: 40),
                Text(
                  current != null
                      ? 'DEPUIS ${slot.startLabel} · FIN ${slot.endLabel}'
                      : 'À ${slot.startLabel} · FIN ${slot.endLabel}',
                  style: const TextStyle(fontSize: 21, color: AppColors.textMuted, letterSpacing: .5),
                ),
              ],
              const SizedBox(height: 40),
              RowFocusTrap(
                remember: false,
                child: Row(children: [
                  PillButton(
                    autofocus: true,
                    label: channel.isRadio ? 'ÉCOUTER EN DIRECT' : 'REGARDER EN DIRECT',
                    icon: Icons.play_arrow_rounded,
                    onSelect: () => Go.channel(context, channel),
                  ),
                  if (slot != null) ...[
                    const SizedBox(width: 30),
                    PillButton(
                      label: 'LIRE LES ÉPISODES',
                      icon: Icons.replay_circle_filled_outlined,
                      onSelect: () => Go.show(context, slot.showSlug, preview: show),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

class _NextBadge extends StatelessWidget {
  const _NextBadge({this.slot});
  final ScheduleSlot? slot;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 10),
        decoration: BoxDecoration(border: Border.all(color: const Color(0x66FFFFFF), width: 1.5)),
        child: Text(slot == null ? 'EN DIRECT' : 'PROCHAINEMENT',
            style: const TextStyle(color: AppColors.focus, fontWeight: FontWeight.w400, fontSize: 24)),
      );
}

class _NewsSection extends StatefulWidget {
  const _NewsSection();

  @override
  State<_NewsSection> createState() => _NewsSectionState();
}

class _NewsSectionState extends State<_NewsSection> {
  /// Carte focalisée : elle s'élargit et montre sa photo. Hors de la rangée,
  /// c'est la première carte qui est ouverte.
  int? _focused;
  late final Future<Paged<News>> Function() _load = () => api.news(limit: 12);

  @override
  Widget build(BuildContext context) => AsyncView<Paged<News>>(
        compact: true,
        loading: const SkeletonRow(
            cardWidth: 416, cardHeight: 252, caption: false, padding: EdgeInsets.symmetric(horizontal: 120)),
        load: _load,
        isEmpty: (p) => p.items.isEmpty,
        builder: (context, page) {
          // Pas de carte vide : on écarte les articles sans titre ni description.
          final items = [
            for (final n in page.items)
              if (htmlToText(n.title).trim().isNotEmpty || htmlToText(n.excerpt).trim().isNotEmpty) n
          ];
          if (items.isEmpty) return const SizedBox.shrink();
          final p = Paged(items, page.nextCursor);
          return RevealScope(
            child: _Section(
              title: 'Dernières actualités',
              subtitle: 'L’essentiel de l’actualité nationale',
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (has) {
                    if (!has && _focused != null) setState(() => _focused = null);
                  },
                  // Deux rangées de cartes : la moitié des articles sur chacune.
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final (from, to) in [
                      (0, (p.items.length + 1) ~/ 2),
                      ((p.items.length + 1) ~/ 2, p.items.length),
                    ])
                      if (to > from)
                        Padding(
                          padding: EdgeInsets.only(top: from == 0 ? 0 : 30),
                          child: HRow(
                            height: 260,
                            children: [
                              for (var i = from; i < to; i++)
                                NewsCard(
                                  news: p.items[i],
                                  withImage: i == (_focused ?? 0),
                                  onFocus: () {
                                    if (_focused != i) setState(() => _focused = i);
                                  },
                                  onSelect: () => Go.news(context, p.items[i]),
                                ),
                            ],
                          ),
                        ),
                  ]),
                ),
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Design.gutter - 12),
                  child: NewsTicker(items: p.items),
                ),
              ]),
            ),
          );
        },
      );
}

/// Bandeau défilant des titres.
class NewsTicker extends StatefulWidget {
  const NewsTicker({super.key, required this.items});
  final List<News> items;

  @override
  State<NewsTicker> createState() => _NewsTickerState();
}

class _NewsTickerState extends State<NewsTicker> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cat =
        widget.items.first.categories.isNotEmpty ? widget.items.first.categories.first.name.toUpperCase() : 'À LA UNE';
    final text = widget.items
        .map((n) => htmlToText(n.title).trim().isNotEmpty ? htmlToText(n.title).trim() : htmlToText(n.excerpt).trim())
        .where((t) => t.isNotEmpty)
        .join('     •     ');
    return Container(
      height: 50,
      color: const Color(0xFF13211A),
      padding: const EdgeInsets.symmetric(horizontal: 36),
      child: Row(children: [
        Text('•  $cat', style: const TextStyle(fontSize: 22, color: AppColors.textMuted, fontWeight: FontWeight.w400)),
        const SizedBox(width: 36),
        Expanded(
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(
                animation: _c,
                builder: (_, child) => OverflowBox(
                  maxWidth: double.infinity,
                  alignment: Alignment.centerLeft,
                  child: Transform.translate(
                      offset: Offset(box.maxWidth - _c.value * (box.maxWidth + text.length * 13), 0), child: child),
                ),
                child: Text(text,
                    maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w400)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Bannière publicitaire statique (hors chemin de focus), rotation des visuels.
class AdBanner extends StatefulWidget {
  const AdBanner({super.key, required this.ads});
  final List<Ad> ads;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  late final List<String> _assets = [
    for (final a in widget.ads)
      if (a.format == 'image') ...a.assets,
  ];
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (_assets.length > 1) {
      _t = Timer.periodic(const Duration(seconds: 8), (_) => setState(() => _i = (_i + 1) % _assets.length));
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_assets.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 270,
      margin: const EdgeInsets.symmetric(horizontal: Design.gutter - 21),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
      child: Stack(fit: StackFit.expand, children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 600),
          child: NetImage(_assets[_i], key: ValueKey(_i), fit: BoxFit.cover),
        ),
        Positioned(
          left: 14,
          top: 26,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xE0143A24), borderRadius: BorderRadius.circular(6)),
            child: const Text('PUBLICITÉ', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w400)),
          ),
        ),
      ]),
    );
  }
}

class _ReplaySection extends StatelessWidget {
  const _ReplaySection();

  @override
  Widget build(BuildContext context) => AsyncView<(Paged<Video>, List<Ad>)>(
        compact: true,
        load: () async => (
          await api.videos(limit: 15),
          await api.ads(placement: 'web').catchError((_) => <Ad>[]),
        ),
        isEmpty: (r) => r.$1.items.isEmpty,
        builder: (context, r) => RevealScope(
          child: Padding(
            padding: const EdgeInsets.only(top: 50),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AdBanner(ads: r.$2),
              _Section(
                title: 'Replay TV',
                child: HRow(
                  height: 400,
                  children: [
                    for (final v in r.$1.items)
                      LandscapeCard(
                        title: v.title,
                        image: v.thumbnail,
                        onSelect: () => VideoScreen.open(context, v),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
}

/// « Capsules vidéos CRTVWeb » : shorts du groupe, sinon shorts YouTube, sinon vidéos récentes.
class _CapsulesSection extends StatelessWidget {
  const _CapsulesSection();

  Future<List<_Capsule>> _load() async {
    final shorts = await api.shorts(limit: 15).catchError((_) => const Paged<Short>([], null));
    if (shorts.items.isNotEmpty) {
      return [
        for (final s in shorts.items) _Capsule(s.title, s.thumbnail, s.duration, s.publishedAt, (c) => Go.short(c, s)),
      ];
    }
    final ext =
        await api.externalVideos(feed: 'shorts', limit: 15).catchError((_) => const Paged<ExternalVideo>([], null));
    if (ext.items.isNotEmpty) {
      return [
        for (final e in ext.items) _Capsule(e.title, e.thumbnail, e.duration, e.publishedAt, null),
      ];
    }
    final v = await api.videos(category: 'crtv-inside', limit: 15);
    final list = v.items.isNotEmpty ? v.items : (await api.videos(limit: 15, cursor: null)).items.reversed.toList();
    return [
      for (final x in list) _Capsule(x.title, x.thumbnail, x.duration, x.publishedAt, (c) => VideoScreen.open(c, x)),
    ];
  }

  @override
  Widget build(BuildContext context) => AsyncView<List<_Capsule>>(
        compact: true,
        loading: const SkeletonRow(
            cardWidth: 405, cardHeight: 590, count: 4, padding: EdgeInsets.symmetric(horizontal: 120)),
        load: _load,
        isEmpty: (l) => l.isEmpty,
        builder: (context, list) => RevealScope(
          child: _Section(
            title: 'Capsules vidéos CRTVWeb',
            child: HRow(
              height: 640,
              perScreen: 4,
              children: [
                for (final c in list)
                  PortraitCard(
                    title: c.title,
                    image: c.image,
                    duration: formatDuration(c.duration),
                    date: frenchDate(c.date),
                    onSelect: () => c.open?.call(context),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Capsule {
  const _Capsule(this.title, this.image, this.duration, this.date, this.open);
  final String title;
  final String? image;
  final int? duration;
  final DateTime? date;
  final void Function(BuildContext)? open;
}

/// « Promo d'antenne » : émissions mises en avant.
/// Promo d'antenne : articles WordPress de la catégorie « Promo d'Antenne »
/// (comme crtv.cm) ; à défaut, les émissions mises en avant de l'API TVE.
class _PromoSection extends StatelessWidget {
  const _PromoSection();

  static Future<_Promos> _load() async {
    try {
      final cat = await api.promoCategory();
      if (cat != null) {
        final p = await api.news(category: cat, limit: 20);
        if (p.items.isNotEmpty) return _Promos(cat, p.items, const []);
      }
    } catch (_) {}
    final shows = await api.shows(featured: true, kind: 'tv', limit: 20);
    return _Promos(null, const [], shows.items);
  }

  @override
  Widget build(BuildContext context) => AsyncView<_Promos>(
        compact: true,
        loading: const SkeletonRow(
            cardWidth: 405, cardHeight: 590, count: 4, padding: EdgeInsets.symmetric(horizontal: 120)),
        load: _load,
        isEmpty: (p) => p.news.isEmpty && p.shows.isEmpty,
        builder: (context, p) => RevealScope(
          child: _Section(
            title: 'Promo d\'antenne',
            child: HRow(
              height: 640,
              perScreen: 4,
              children: [
                for (final n in p.news)
                  PortraitCard(
                    title: n.title.isNotEmpty ? n.title : htmlToText(n.excerpt),
                    image: n.image,
                    onSelect: () => PromoScreen.open(context, n, category: p.category),
                  ),
                for (final s in p.shows)
                  PortraitCard(
                    title: s.title,
                    image: s.portraitImage,
                    onSelect: () => Go.show(context, s.slug, preview: s, promo: true),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Promos {
  const _Promos(this.category, this.news, this.shows);
  final String? category;
  final List<News> news;
  final List<Show> shows;
}
