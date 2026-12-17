import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../utils/format.dart';
import '../theme.dart';
import '../logos.dart';
import 'common.dart';
import 'focusable.dart';

/// Carte « Les directs TV » : logo de chaîne + programme en cours + progression.
/// Au focus, la carte s'élargit et affiche la vignette du programme.
class LiveChannelCard extends StatelessWidget {
  const LiveChannelCard({
    super.key,
    required this.channel,
    required this.onSelect,
    this.expandOnFocus = true,
    this.autofocus = false,
    this.width = 275,
  });

  final Channel channel;
  final VoidCallback onSelect;
  final bool expandOnFocus;
  final bool autofocus;
  final double width;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final slot = channel.now?.current ?? channel.now?.next;
    final airing = slot != null && slot.isAiringAt(now);
    final title = slot?.showTitle ?? (channel.isRadio ? 'Radio en direct' : 'En direct');
    return TvFocusable(
      outline: true,
      autofocus: autofocus,
      onSelect: onSelect,
      builder: (context, f) {
        final wide = f && expandOnFocus;
        final width = RowCardWidth.of(context) ?? this.width;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: wide ? width * 2.02 : width,
          height: 240,
          decoration: BoxDecoration(
            color: f ? AppColors.cardFocused : AppColors.card,
          ),
          padding: const EdgeInsets.all(18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (wide) ...[
              SizedBox(
                  width: 160,
                  child: NetImage(slot?.showPoster ?? channel.logo,
                      asset: slot?.showPoster == null ? channel.assetLogo : null,
                      fit: slot?.showPoster == null ? BoxFit.contain : BoxFit.cover)),
              const SizedBox(width: 20),
            ],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  height: 78,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: NetImage(
                        channel.logo,
                        asset: channel.assetLogo,
                        fit: BoxFit.contain,
                        alignment: Alignment.topLeft,
                        placeholder: Text(channel.name, style: AppText.cardTitle),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  airing || slot == null ? title : 'À ${slot.startLabel} · $title',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle.copyWith(fontWeight: FontWeight.w400),
                ),
                const SizedBox(height: 14),
                ThinProgress(airing ? slot.progressAt(now) : 0),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// Carte vidéo 16:9 (« Replay TV »).
class LandscapeCard extends StatelessWidget {
  const LandscapeCard({
    super.key,
    required this.title,
    required this.image,
    required this.onSelect,
    this.meta,
    this.width = 448,
    this.autofocus = false,
    this.badge,
  });

  final String title;
  final String? image;
  final String? meta;
  final VoidCallback onSelect;
  final double width;
  final bool autofocus;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final width = RowCardWidth.of(context) ?? this.width;
    return TvFocusable(
      autofocus: autofocus,
      onSelect: onSelect,
      builder: (context, f) => FocusFrame(
        focused: f,
        child: SizedBox(
          width: width,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                NetImage(image),
                if (f) const _PlayGlyph(),
                if (badge != null) Positioned(left: 12, top: 12, child: badge!),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
              child: Text(title,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.cardTitle.copyWith(fontSize: 25)),
            ),
            if (meta != null && meta!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(meta!, style: AppText.cardMeta),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Carte portrait 9:16 (« Capsules vidéos », « Promo d'antenne »).
class PortraitCard extends StatelessWidget {
  const PortraitCard({
    super.key,
    required this.title,
    required this.image,
    required this.onSelect,
    this.duration,
    this.date,
    this.width = 300,
  });

  final String title;
  final String? image;
  final String? duration;
  final String? date;
  final VoidCallback onSelect;
  final double width;

  @override
  Widget build(BuildContext context) {
    final hasMeta = (duration?.isNotEmpty ?? false) || (date?.isNotEmpty ?? false);
    // Rangée « 4 par écran » (Promo d'antenne) : carte élargie, hauteur d'image inchangée.
    final width = RowCardWidth.of(context) ?? this.width;
    final imageHeight = this.width * 16 / 9;
    return TvFocusable(
      onSelect: onSelect,
      builder: (context, f) => FocusFrame(
        focused: f,
        child: SizedBox(
          width: width,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: imageHeight,
              child: Stack(fit: StackFit.expand, children: [
                NetImage(image),
                if (f)
                  const Positioned(
                    left: 14,
                    bottom: 18,
                    child: _PlayGlyph(size: 44, centered: false),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
            Text(title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppText.cardTitle.copyWith(fontSize: 20, fontWeight: FontWeight.w400)),
            if (hasMeta) ...[
              const SizedBox(height: 16),
              Row(children: [
                if (duration?.isNotEmpty ?? false) ...[
                  const Icon(Icons.schedule, size: 16, color: AppColors.textDim),
                  const SizedBox(width: 8),
                  Text(duration!, style: const TextStyle(fontSize: 14, color: AppColors.textDim)),
                  const SizedBox(width: 24),
                ],
                if (date?.isNotEmpty ?? false) ...[
                  const Icon(Icons.circle, size: 8, color: AppColors.textDim),
                  const SizedBox(width: 16),
                  Flexible(
                    child: Text(date!,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: AppColors.textDim)),
                  ),
                ],
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Carte actualité (avec ou sans image).
class NewsCard extends StatelessWidget {
  const NewsCard(
      {super.key,
      required this.news,
      required this.onSelect,
      this.withImage = false,
      this.autofocus = false,
      this.onFocus});
  final News news;
  final VoidCallback onSelect;

  /// Carte élargie avec la photo (la carte focalisée de la rangée, sinon la première).
  final bool withImage;
  final bool autofocus;
  final VoidCallback? onFocus;

  @override
  Widget build(BuildContext context) {
    // Carte ouverte : la photo de l'article, sinon le logo CRTV ; titre + description.
    final showImage = withImage;
    final hasPhoto = news.image != null && news.image!.isNotEmpty;
    final desc = htmlToText(news.excerpt).trim();
    final title = htmlToText(news.title).trim();
    // Sans titre : la description prend sa place (3 lignes), jamais de carte vide.
    final hasTitle = title.isNotEmpty;
    final both = hasTitle && desc.isNotEmpty && showImage;
    final kicker = [
      if (news.categories.isNotEmpty) news.categories.first.name.toUpperCase(),
      if (news.publishedAt != null) shortDate(news.publishedAt),
    ].join(' · ');
    return TvFocusable(
      outline: true,
      autofocus: autofocus,
      onSelect: onSelect,
      onFocus: onFocus,
      builder: (context, f) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        width: showImage ? 702 : 416,
        height: 252,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: f ? AppColors.cardFocused : AppColors.card,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (showImage) ...[
            SizedBox(
              width: 306,
              child: ClipRect(
                child: hasPhoto
                    ? NetImage(news.image)
                    : const ColoredBox(
                        color: Color(0xFF0E1A14),
                        child: Padding(
                          padding: EdgeInsets.all(40),
                          child: NetImage(null, asset: Logos.crtv, fit: BoxFit.contain),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 20),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: showImage ? 0 : 10, top: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(kicker, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.kicker),
                SizedBox(height: both ? 16 : 38),
                if (hasTitle)
                  Text(title,
                      maxLines: both ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.cardTitle.copyWith(fontSize: 25))
                else
                  Text(desc,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.cardTitle.copyWith(fontSize: 23, fontWeight: FontWeight.w400)),
                if (both) ...[
                  const SizedBox(height: 10),
                  Text(desc,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 20, color: AppColors.textDim, height: 1.3)),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Carte carrée (audio / podcast / émission radio).
class SquareCard extends StatelessWidget {
  const SquareCard(
      {super.key, required this.title, required this.image, required this.onSelect, this.meta, this.size = 280});
  final String title;
  final String? image;
  final String? meta;
  final VoidCallback onSelect;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: onSelect,
      builder: (context, f) => FocusFrame(
        focused: f,
        child: SizedBox(
          width: size,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: size,
              child: Stack(fit: StackFit.expand, children: [
                NetImage(image),
                if (f) const _PlayGlyph(icon: Icons.graphic_eq_rounded),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
              child: Text(title,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.cardTitle.copyWith(fontSize: 21)),
            ),
            if (meta != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(meta!,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.cardMeta.copyWith(fontSize: 16)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _PlayGlyph extends StatelessWidget {
  const _PlayGlyph({this.size = 64, this.centered = true, this.icon = Icons.play_arrow_rounded});
  final double size;
  final bool centered;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final glyph = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0x66000000),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Icon(icon, color: Colors.white, size: size * .6),
    );
    return centered ? Center(child: glyph) : glyph;
  }
}
