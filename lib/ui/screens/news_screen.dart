import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../logos.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/focusable.dart';
import 'shell.dart';

/// Onglet « Infos » : filtres par catégorie, grille d'actualités et aperçu de l'article focalisé.
class NewsListScreen extends StatefulWidget {
  const NewsListScreen({super.key});

  @override
  State<NewsListScreen> createState() => _NewsListScreenState();
}

class _NewsListScreenState extends State<NewsListScreen> {
  late final Future<List<NewsCategory>> _cats = api.newsCategories().catchError((_) => <NewsCategory>[]);
  String? _category; // null = « À la Une »
  int? _focused;

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: SectionScroll(
        padding: const EdgeInsets.only(top: 14, bottom: 130),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FutureBuilder<List<NewsCategory>>(
            future: _cats,
            builder: (context, snap) {
              final cats = (snap.data ?? const <NewsCategory>[]).where((c) => c.postsCount > 0).toList();
              return HRow(
                alignStart: false,
                height: 64,
                spacing: 12,
                padding: const EdgeInsets.symmetric(horizontal: 96),
                children: [
                  FilterChipTv(label: 'A la Une', selected: _category == null, onSelect: () => _setCat(null)),
                  for (final c in cats)
                    FilterChipTv(label: c.name, selected: _category == c.slug, onSelect: () => _setCat(c.slug)),
                ],
              );
            },
          ),
          const SizedBox(height: 44),
          AsyncView<Paged<News>>(
            key: ValueKey(_category),
            loading: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 96),
              child: SkeletonGrid(aspect: 416 / 252),
            ),
            load: () => api.news(category: _category, limit: 40),
            isEmpty: (p) => p.items.isEmpty,
            empty: const EmptyPanel('Aucune actualité pour le moment.', icon: Icons.newspaper_outlined),
            // Pas de carte vide : un article sans titre ni description est ignoré.
            builder: (context, p) => _grid(p.items
                .where((n) => htmlToText(n.title).trim().isNotEmpty || htmlToText(n.excerpt).trim().isNotEmpty)
                .toList()),
          ),
        ]),
      ),
    );
  }

  void _setCat(String? c) {
    if (c == _category) return;
    setState(() {
      _category = c;
      _focused = null;
    });
  }

  Widget _grid(List<News> items) => LayoutBuilder(builder: (context, box) {
        // 4 cartes par rangée, largeur adaptée à la place disponible (marges de 96 px).
        final tileW = ((box.maxWidth - 192 - 3 * 20) / 4).floorToDouble();
        return _gridRows(items, tileW);
      });

  Widget _gridRows(List<News> items, double tileW) {
    const perRow = 4;
    final rows = <Widget>[];
    for (var start = 0; start < items.length; start += perRow) {
      final end = (start + perRow).clamp(0, items.length);
      final focusedHere = _focused != null && _focused! >= start && _focused! < end;
      rows.add(RevealScope(
        alignment: 0,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 96),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (var i = start; i < end; i++) ...[
                if (i > start) const SizedBox(width: 20),
                _NewsTile(
                  news: items[i],
                  width: tileW,
                  autofocus: i == 0,
                  onFocus: () => setState(() => _focused = i),
                  onSelect: () => Go.news(context, items[i]),
                ),
              ],
            ]),
            if (focusedHere)
              _Preview(news: items[_focused!], column: _focused! - start, tileW: tileW)
            else
              const SizedBox(height: 40),
          ]),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

/// Puce de filtre (catégories).
class FilterChipTv extends StatelessWidget {
  const FilterChipTv(
      {super.key, required this.label, required this.selected, required this.onSelect, this.minWidth = 0});
  final String label;
  final bool selected;
  final VoidCallback onSelect;
  final double minWidth;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 60,
          constraints: BoxConstraints(minWidth: minWidth),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: f ? const Color(0xFF0A120E) : (selected ? const Color(0xFF2E2614) : Colors.transparent),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(label,
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w400,
                color: f || selected ? AppColors.text : AppColors.textMuted,
              )),
        ),
      );
}

class _NewsTile extends StatelessWidget {
  const _NewsTile(
      {required this.news, required this.onSelect, required this.onFocus, this.autofocus = false, this.width = 416});
  final News news;
  final double width;
  final VoidCallback onSelect;
  final VoidCallback onFocus;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final h = (width * .606).roundToDouble();
    final title = htmlToText(news.title).trim();
    final desc = htmlToText(news.excerpt).trim();
    return TvFocusable(
      outline: true,
      autofocus: autofocus,
      onFocus: onFocus,
      onSelect: onSelect,
      builder: (_, f) => Container(
        width: width,
        height: h,
        color: AppColors.card,
        // Au focus, le texte laisse place à l'image (ou au logo CRTV) en fondu enchaîné
        // avec un léger zoom ; l'inverse en quittant la carte.
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: Tween(begin: 1.06, end: 1.0).animate(anim), child: child),
          ),
          child: f
              ? SizedBox.expand(
                  key: const ValueKey('image'),
                  child: news.image != null ? NetImage(news.image, placeholder: const _LogoFill()) : const _LogoFill(),
                )
              : Padding(
                  key: const ValueKey('text'),
                  padding: const EdgeInsets.fromLTRB(24, 30, 24, 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_kicker(news), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.kicker),
                    SizedBox(height: title.isEmpty ? 22 : 40),
                    // Pas de titre : la description prend sa place.
                    Text(title.isNotEmpty ? title : desc,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: title.isNotEmpty
                            ? AppText.cardTitle.copyWith(fontSize: 25)
                            : const TextStyle(fontSize: 23, height: 1.35, color: AppColors.textDim)),
                  ]),
                ),
        ),
      ),
    );
  }
}

/// Logo CRTV centré sur fond sombre (actualité sans image).
class _LogoFill extends StatelessWidget {
  const _LogoFill();

  @override
  Widget build(BuildContext context) => Container(
        color: const Color(0xFF0E1A14),
        padding: const EdgeInsets.all(40),
        child: NetImage(null, asset: Logos.crtv, fit: BoxFit.contain),
      );
}

String _kicker(News n) => [
      if (n.categories.isNotEmpty) n.categories.first.name.toUpperCase(),
      shortDate(n.publishedAt),
    ].where((s) => s.isNotEmpty).join(' · ');

class _Preview extends StatelessWidget {
  const _Preview({required this.news, required this.column, required this.tileW});
  final News news;
  final int column;
  final double tileW;

  @override
  Widget build(BuildContext context) {
    var excerpt = htmlToText(news.excerpt).trim();
    var title = htmlToText(news.title).trim();
    // Sans titre : la description sert de titre (et n'est pas répétée dessous).
    if (title.isEmpty) {
      title = excerpt;
      excerpt = '';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.only(left: column * (tileW + 20) + tileW / 2 - 16),
        child: CustomPaint(size: const Size(32, 18), painter: _Arrow()),
      ),
      const SizedBox(height: 14),
      Text(_kicker(news), style: AppText.kicker),
      const SizedBox(height: 20),
      Text(title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w400)),
      const SizedBox(height: 4),
      SizedBox(
        width: tileW * 4 + 60,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: excerpt.isEmpty ? '' : '$excerpt '),
            const TextSpan(text: 'OK pour lire la suite.', style: TextStyle(color: AppColors.text)),
          ]),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 27, color: AppColors.textMuted),
        ),
      ),
      const SizedBox(height: 50),
    ]);
  }
}

class _Arrow extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = AppColors.focus);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
