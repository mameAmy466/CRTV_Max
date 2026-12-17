import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/app_data.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../logos.dart';
import '../theme.dart';
import '../widgets/chrome.dart';
import '../widgets/common.dart';
import '../widgets/focusable.dart';
import '../widgets/skeleton.dart';
import 'player_screen.dart';

/// Fiche « Promo d'antenne » (article WordPress de la catégorie Promo d'Antenne) :
/// visuel à gauche, titre + « rubrique • date • auteur », encart média avec
/// « REGARDER », puis « Articles similaires ».
class PromoScreen extends StatelessWidget {
  const PromoScreen({super.key, required this.news, this.category});
  final News news;

  /// Identifiant de la catégorie WordPress (pour les articles similaires).
  final String? category;

  static Future<void> open(BuildContext context, News n, {String? category}) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => PromoScreen(news: n, category: category)));

  @override
  Widget build(BuildContext context) {
    return SubPage(
      okLabel: 'Regarder la chaîne',
      child: AsyncView<News>(
        loading: const SkeletonPage(),
        load: () async {
          try {
            return await api.newsItem(news.slug);
          } catch (_) {
            return news;
          }
        },
        builder: (context, n) => _PromoBody(news: n, category: category ?? _cat(n)),
      ),
    );
  }

  static String? _cat(News n) {
    final c = n.categories.where((c) => c.name.toLowerCase().contains('promo'));
    return c.isNotEmpty ? c.first.slug : null;
  }
}

/// Média trouvé dans le contenu de l'article.
class _Media {
  const _Media({this.image, this.video, this.youtube = false});
  final String? image;
  final String? video; // URL lisible (mp4 / m3u8)
  final bool youtube;

  static _Media parse(News n) {
    final html = n.content ?? '';
    String? video;
    for (final re in [
      RegExp(r'''<video[^>]+src=["']([^"']+)''', caseSensitive: false),
      RegExp(r'''<source[^>]+src=["']([^"']+)''', caseSensitive: false),
      RegExp(r'''["'](https?://[^"']+\.(?:mp4|m3u8)(?:\?[^"']*)?)["']''', caseSensitive: false),
    ]) {
      video ??= re.firstMatch(html)?.group(1);
    }
    String? image;
    var youtube = false;
    final yt = RegExp(r'(?:youtube\.com/(?:embed/|watch\?v=)|youtu\.be/)([\w-]{11})').firstMatch(html);
    if (yt != null) {
      youtube = true;
      image = 'https://img.youtube.com/vi/${yt.group(1)}/hqdefault.jpg';
    }
    final poster = RegExp(r'''<video[^>]+poster=["']([^"']+)''', caseSensitive: false).firstMatch(html);
    image ??= poster?.group(1);
    // Sinon : première image du contenu différente du visuel à la une.
    if (image == null) {
      for (final m in RegExp(r'''<img[^>]+src=["']([^"']+)''', caseSensitive: false).allMatches(html)) {
        final src = m.group(1)!;
        if (n.image == null || !_sameImage(src, n.image!)) {
          image = src;
          break;
        }
      }
    }
    return _Media(image: image, video: video, youtube: youtube);
  }

  static bool _sameImage(String a, String b) {
    String base(String u) => u.split('/').last.split('?').first.replaceAll(RegExp(r'-\d+x\d+(?=\.)'), '');
    return base(a) == base(b);
  }
}

class _PromoBody extends StatefulWidget {
  const _PromoBody({required this.news, this.category});
  final News news;
  final String? category;

  @override
  State<_PromoBody> createState() => _PromoBodyState();
}

class _PromoBodyState extends State<_PromoBody> {
  List<News>? _similar;
  final _scroll = ScrollController();

  /// Article affiché : change sur place quand on choisit un article similaire.
  late News _cur = widget.news;
  News get n => _cur;

  @override
  void initState() {
    super.initState();
    _loadSimilar();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Affiche l'article choisi sans quitter la page (le focus reste sur la carte).
  Future<void> _show(News s) async {
    if (s.slug == _cur.slug) return;
    setState(() => _cur = s);
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
    try {
      final full = await api.newsItem(s.slug);
      if (mounted && _cur.slug == s.slug) setState(() => _cur = full);
    } catch (_) {}
  }

  Future<void> _loadSimilar() async {
    try {
      final cat = widget.category ?? await api.promoCategory();
      final p = await api.news(category: cat, limit: 16);
      if (!mounted) return;
      final others = p.items.where((x) => x.slug != widget.news.slug).toList();
      setState(() => _similar = [widget.news, ...others]);
    } catch (_) {
      if (mounted) setState(() => _similar = const []);
    }
  }

  /// Chaîne évoquée par l'article (CRTV Sports, CRTV News…), sinon CRTV.
  Channel _channel() {
    final text = '${n.title} ${htmlToText(n.content)}'.toLowerCase();
    String slug = 'crtv';
    if (text.contains('crtv sport') || text.contains('crtv sports')) {
      slug = 'crtv-sport';
    } else if (text.contains('crtv news')) {
      slug = 'crtv-news';
    }
    final all = AppData.channels.where((c) => !c.isRadio);
    final match = all.where((c) => c.slug == slug);
    if (match.isNotEmpty) return match.first;
    if (all.isNotEmpty) return all.first;
    return Channel(slug: slug, name: slug.toUpperCase().replaceAll('-', ' '), kind: 'tv');
  }

  void _watch(_Media m) {
    final v = m.video;
    if (v != null) {
      PlayerScreen.open(
        context,
        PlayRequest(
          title: n.title,
          kicker: 'PROMO D\'ANTENNE',
          artwork: m.image ?? n.image,
          resolve: () async =>
              Playback(protocol: v.toLowerCase().contains('.m3u8') ? 'hls' : 'mp4', url: v),
        ),
      );
    } else {
      Go.channel(context, _channel());
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = _Media.parse(n);
    final category = n.categories.isNotEmpty ? n.categories.first.name : 'Promo d\'Antenne';
    final meta = [category, frenchDate(n.publishedAt), n.author].whereType<String>().where((s) => s.isNotEmpty);
    final title = n.title.isNotEmpty ? n.title : htmlToText(n.excerpt);
    final similar = _similar;
    return Stack(children: [
      const Positioned(top: 44, right: 100, child: SizedBox(width: 130, height: 60, child: _Logo())),
      SectionScroll(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(0, 128, 0, 60),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RevealScope(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 158),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 467,
                  height: 422,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: n.image != null
                        ? NetImage(n.image)
                        : Container(
                            color: const Color(0xFF0E1A14),
                            padding: const EdgeInsets.all(60),
                            child: NetImage(null, asset: Logos.crtv, fit: BoxFit.contain),
                          ),
                  ),
                ),
                const SizedBox(width: 40),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w700, height: 1.15)),
                    const SizedBox(height: 18),
                    Text.rich(
                      TextSpan(children: [
                        for (final (i, m) in meta.indexed) ...[
                          if (i > 0)
                            const TextSpan(text: '  •  ', style: TextStyle(color: AppColors.accent)),
                          TextSpan(text: m),
                        ],
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 44),
                    _MediaPanel(
                      news: n,
                      media: media,
                      onWatch: () => _watch(media),
                      onRead: () => Go.news(context, n),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          if (similar == null || similar.length > 1)
            RevealScope(
              child: Padding(
                padding: const EdgeInsets.only(top: 50),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 158),
                    child: Text('Articles similaires', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 24),
                  if (similar == null)
                    const SkeletonRow(
                        cardWidth: 270, cardHeight: 300, count: 6, padding: EdgeInsets.symmetric(horizontal: 158))
                  else
                    HRow(
                      height: 320,
                      padding: const EdgeInsets.symmetric(horizontal: 150),
                      spacing: 30,
                      // Défilement minimal : la rangée reste pleine quand on change d'article.
                      alignStart: false,
                      children: [
                        for (final s in similar)
                          _SimilarCard(
                            news: s,
                            current: s.slug == n.slug,
                            onSelect: () => _show(s),
                          ),
                      ],
                    ),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _Logo extends StatelessWidget {
  const _Logo();
  @override
  Widget build(BuildContext context) => NetImage(null, asset: Logos.crtv, fit: BoxFit.contain);
}

/// Encart média : visuel de la vidéo / de l'émission promue + « REGARDER ».
class _MediaPanel extends StatelessWidget {
  const _MediaPanel({required this.news, required this.media, required this.onWatch, required this.onRead});
  final News news;
  final _Media media;
  final VoidCallback onWatch;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final excerpt = htmlToText(news.excerpt ?? news.content);
    return Container(
      height: 250,
      padding: const EdgeInsets.all(20),
      color: const Color(0xFF132A1D),
      child: Row(children: [
        if (media.image != null)
          SizedBox(width: 375, height: 210, child: NetImage(media.image))
        else
          Expanded(
            child: Text(excerpt,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 25, height: 1.45, color: AppColors.textDim)),
          ),
        if (media.image != null) const Spacer() else const SizedBox(width: 30),
        RowFocusTrap(
          remember: false,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            _PanelButton(autofocus: true, icon: Icons.play_arrow_rounded, label: 'REGARDER', onSelect: onWatch),
            if (htmlToText(news.content).length > 40) ...[
              const SizedBox(height: 16),
              _PanelButton(icon: Icons.article_outlined, label: 'LIRE L\'ARTICLE', onSelect: onRead),
            ],
          ]),
        ),
        const SizedBox(width: 22),
      ]),
    );
  }
}

class _PanelButton extends StatelessWidget {
  const _PanelButton({required this.icon, required this.label, required this.onSelect, this.autofocus = false});
  final IconData icon;
  final String label;
  final VoidCallback onSelect;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TvFocusable(
        autofocus: autofocus,
        outline: false,
        onSelect: onSelect,
        builder: (context, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 244,
          height: 70,
          decoration: BoxDecoration(
            color: f ? const Color(0xFF2A3A30) : const Color(0x1AFFFFFF),
            border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 36, color: f ? Colors.white : AppColors.textDim),
            const SizedBox(width: 14),
            Text(label,
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: f ? Colors.white : AppColors.textDim)),
          ]),
        ),
      );
}

class _SimilarCard extends StatelessWidget {
  const _SimilarCard({required this.news, required this.onSelect, this.current = false});
  final News news;
  final VoidCallback onSelect;

  /// Article actuellement affiché en haut de la page.
  final bool current;

  @override
  Widget build(BuildContext context) {
    final caption = (news.title.isNotEmpty ? news.title : htmlToText(news.excerpt));
    const w = 250.0;
    return TvFocusable(
      onSelect: onSelect,
      builder: (context, f) => FocusFrame(
        focused: f,
        child: SizedBox(
          width: w,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 238,
              width: w,
              child: Stack(fit: StackFit.expand, children: [
                news.image != null
                    ? NetImage(news.image)
                    : Container(
                        color: const Color(0xFF0E1A14),
                        padding: const EdgeInsets.all(40),
                        child: NetImage(null, asset: Logos.crtv, fit: BoxFit.contain),
                      ),
                if (current)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      color: AppColors.focus,
                      child: const Text('À L\'ÉCRAN',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.black)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
            Text(caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.2)),
          ]),
        ),
      ),
    );
  }
}
