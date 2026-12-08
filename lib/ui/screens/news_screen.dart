import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../utils/format.dart';
import '../actions.dart';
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
            builder: (context, p) => _grid(p.items),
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
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        autofocus: autofocus,
        onFocus: onFocus,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: width,
          height: (width * .606).roundToDouble(),
          decoration: BoxDecoration(
            color: AppColors.card,
          ),
          child: f && news.image != null
              ? NetImage(news.image)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(24, 30, 24, 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_kicker(news), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.kicker),
                    const SizedBox(height: 40),
                    Text(news.title,
                        maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.cardTitle.copyWith(fontSize: 25)),
                  ]),
                ),
        ),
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
    final excerpt = htmlToText(news.excerpt);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.only(left: column * (tileW + 20) + tileW / 2 - 16),
        child: CustomPaint(size: const Size(32, 18), painter: _Arrow()),
      ),
      const SizedBox(height: 14),
      Text(_kicker(news), style: AppText.kicker),
      const SizedBox(height: 20),
      Text(news.title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w400)),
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
