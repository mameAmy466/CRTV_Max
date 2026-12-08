import 'package:flutter/material.dart';

/// Squelettes de chargement : formes grises à la place du contenu, avec un reflet
/// qui balaie l'écran (« shimmer »).

const _base = Color(0xFF16241D);
const _shine = Color(0xFF24382E);

/// Applique le reflet animé à tous les [SkeletonBox] du sous-arbre.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final t = _c.value * 3 - 1; // -1 → 2 : le reflet traverse puis sort
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [_base, _shine, _base],
              stops: [(t - .25).clamp(0.0, 1.0), t.clamp(0.0, 1.0), (t + .25).clamp(0.0, 1.0)],
            ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height));
          },
          child: child,
        ),
      );
}

/// Forme grise (carte, ligne de texte, bouton…).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height, this.radius = 6});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: _base, borderRadius: BorderRadius.circular(radius)),
      );
}

/// Lignes de texte (titre + paragraphe).
class SkeletonText extends StatelessWidget {
  const SkeletonText({super.key, this.lines = 3, this.width = 760, this.titleHeight = 52});
  final int lines;
  final double width;
  final double titleHeight;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SkeletonBox(width: width * .45, height: 26),
        const SizedBox(height: 24),
        SkeletonBox(width: width * .8, height: titleHeight),
        const SizedBox(height: 26),
        for (var i = 0; i < lines; i++) ...[
          SkeletonBox(width: i == lines - 1 ? width * .6 : width, height: 24),
          const SizedBox(height: 14),
        ],
      ]);
}

/// Rangée de cartes avec son titre de section.
class SkeletonRow extends StatelessWidget {
  const SkeletonRow({
    super.key,
    this.cardWidth = 414,
    this.cardHeight = 233,
    this.count = 5,
    this.spacing = 30,
    this.padding = const EdgeInsets.symmetric(horizontal: 107),
    this.title = true,
    this.caption = true,
  });
  final double cardWidth;
  final double cardHeight;
  final int count;
  final double spacing;
  final EdgeInsets padding;
  final bool title;
  final bool caption;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: Padding(
          padding: padding.copyWith(right: 0, top: padding.top + 24, bottom: padding.bottom + 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title) ...[const SkeletonBox(width: 300, height: 34), const SizedBox(height: 24)],
            ClipRect(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) SizedBox(width: spacing),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SkeletonBox(width: cardWidth, height: cardHeight),
                      if (caption) ...[
                        const SizedBox(height: 14),
                        SkeletonBox(width: cardWidth * .8, height: 22),
                      ],
                    ]),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      );
}

/// Grille de cartes (4 par rangée).
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({super.key, this.rows = 2, this.perRow = 4, this.aspect = 16 / 9, this.spacing = 24});
  final int rows;
  final int perRow;
  final double aspect;
  final double spacing;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: LayoutBuilder(builder: (context, box) {
          final w = ((box.maxWidth - (perRow - 1) * spacing) / perRow).floorToDouble();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var r = 0; r < rows; r++)
              Padding(
                padding: const EdgeInsets.only(bottom: 30),
                child: Row(children: [
                  for (var i = 0; i < perRow; i++) ...[
                    if (i > 0) SizedBox(width: spacing),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SkeletonBox(width: w, height: w / aspect),
                      const SizedBox(height: 14),
                      SkeletonBox(width: w * .75, height: 22),
                    ]),
                  ],
                ]),
              ),
          ]);
        }),
      );
}

/// Liste verticale (guide, résultats de recherche).
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6, this.itemHeight = 96, this.spacing = 12, this.thumb = true});
  final int count;
  final double itemHeight;
  final double spacing;
  final bool thumb;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: _FitHeight(
          child: Column(children: [
            for (var i = 0; i < count; i++)
              Padding(
                padding: EdgeInsets.only(bottom: spacing),
                child: Row(children: [
                  if (thumb) ...[
                    SkeletonBox(width: itemHeight * 16 / 9 * .75, height: itemHeight),
                    const SizedBox(width: 24),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SkeletonBox(width: 160, height: 20),
                      const SizedBox(height: 14),
                      FractionallySizedBox(widthFactor: i.isEven ? .7 : .5, child: const SkeletonBox(height: 26)),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      );
}

/// Page générique : texte à gauche, visuel à droite, puis une rangée.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage(
      {super.key,
      this.padding = const EdgeInsets.fromLTRB(96, 70, 0, 0),
      this.visual = true,
      this.visualFirst = false});
  final EdgeInsets padding;
  final bool visual;

  /// Visuel à gauche (lecteur des Directs), texte à droite.
  final bool visualFirst;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: _FitHeight(
          child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (visualFirst) ...[
                  const SkeletonBox(width: 768, height: 432),
                  const SizedBox(width: 56),
                ],
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(height: 12),
                    SkeletonText(),
                    SizedBox(height: 30),
                    Row(children: [
                      SkeletonBox(width: 300, height: 72, radius: 8),
                      SizedBox(width: 26),
                      SkeletonBox(width: 280, height: 72, radius: 8),
                    ]),
                  ]),
                ),
                if (visual && !visualFirst) ...[
                  const SizedBox(width: 60),
                  const SkeletonBox(width: 864, height: 486),
                  const SizedBox(width: 96),
                ],
              ]),
              const SizedBox(height: 60),
              const SkeletonBox(width: 300, height: 34),
              const SizedBox(height: 24),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: Row(children: [
                  for (var i = 0; i < 5; i++) ...[
                    if (i > 0) const SizedBox(width: 14),
                    const SkeletonBox(width: 414, height: 233),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Hauteur bornée (page) : le squelette est coupé en bas ; hauteur libre (dans une
/// liste défilante) : il prend sa taille naturelle.
class _FitHeight extends StatelessWidget {
  const _FitHeight({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => box.hasBoundedHeight
            ? ClipRect(
                child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: child),
              )
            : child,
      );
}
