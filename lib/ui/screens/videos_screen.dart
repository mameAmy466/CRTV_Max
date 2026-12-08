import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../services/resume_store.dart';
import '../../services/settings.dart';
import '../theme.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/focusable.dart';
import 'news_screen.dart' show FilterChipTv;
import 'shell.dart';
import 'video_screen.dart';

/// Onglet « Vidéos & replays ».
class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});

  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  late final Future<List<Category>> _cats = api.categories(has: 'videos').catchError((_) => <Category>[]);
  Category? _category;
  int _resumeVersion = 0;

  String _pretty(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();

  Future<void> _open(Video v) async {
    await VideoScreen.open(context, v);
    if (mounted) setState(() => _resumeVersion++);
  }

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: FutureBuilder<List<Category>>(
        future: _cats,
        builder: (context, snap) {
          final cats = snap.data ?? const <Category>[];
          return SectionScroll(
            padding: const EdgeInsets.only(top: 10, bottom: 130),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RevealScope(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 96),
                    child: Text('Vidéos & replays', style: TextStyle(fontSize: 58, fontWeight: FontWeight.w400)),
                  ),
                  const SizedBox(height: 30),
                  HRow(
                    alignStart: false,
                    height: 66,
                    spacing: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 96),
                    children: [
                      FilterChipTv(
                          label: 'Tout', selected: _category == null, onSelect: () => setState(() => _category = null)),
                      for (final c in cats)
                        FilterChipTv(
                          label: _pretty(c.name),
                          minWidth: 180,
                          selected: _category?.slug == c.slug,
                          onSelect: () => setState(() => _category = c),
                        ),
                    ],
                  ),
                ]),
              ),
              if (_category == null) ...[
                _ResumeRow(key: ValueKey(_resumeVersion), onOpen: _open),
                _Row(
                    title: 'Derniers journaux TV',
                    load: () => api.videos(category: 'journaux-editions', limit: 16),
                    onOpen: _open),
                _Row(title: 'Dernières vidéos', load: () => api.videos(limit: 16), onOpen: _open),
                for (final c in cats.where((c) => c.slug != 'journaux-editions'))
                  _Row(title: _pretty(c.name), load: () => api.videos(category: c.slug, limit: 16), onOpen: _open),
              ] else
                _Grid(key: ValueKey(_category!.slug), category: _category!, onOpen: _open),
            ]),
          );
        },
      ),
    );
  }
}

/// « Reprendre la lecture » (positions sauvegardées localement).
class _ResumeRow extends StatelessWidget {
  const _ResumeRow({super.key, required this.onOpen});
  final Future<void> Function(Video) onOpen;

  @override
  Widget build(BuildContext context) {
    if (!AppSettings.instance.resume.value) return const SizedBox.shrink();
    return AsyncView<List<ResumeEntry>>(
      compact: true,
      loading: const SizedBox.shrink(),
      load: ResumeStore.all,
      isEmpty: (l) => l.isEmpty,
      builder: (context, list) => RevealScope(
        child: Padding(
          padding: const EdgeInsets.only(top: 50),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 96),
              child: SectionHeader('Reprendre la lecture'),
            ),
            HRow(
              height: 190,
              spacing: 24,
              perScreen: 4,
              padding: const EdgeInsets.symmetric(horizontal: 100),
              children: [
                for (final e in list)
                  _ResumeCard(
                    entry: e,
                    onSelect: () => onOpen(
                      Video(slug: e.slug, title: e.title, thumbnail: e.thumbnail, duration: e.duration),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.entry, required this.onSelect});
  final ResumeEntry entry;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final w = RowCardWidth.of(context) ?? 574;
    return TvFocusable(
      outline: true,
      onSelect: onSelect,
      builder: (_, f) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: w,
        height: 184,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          SizedBox(
              width: w < 500 ? 150 : 236,
              child: ClipRRect(borderRadius: BorderRadius.circular(6), child: NetImage(entry.thumbnail))),
          SizedBox(width: w < 500 ? 16 : 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 8),
              Text(entry.showTitle ?? entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: w < 500 ? 25 : 31, fontWeight: FontWeight.w400)),
              const Spacer(),
              Text('${entry.remainingMinutes} min restantes',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: w < 500 ? 22 : 26, color: AppColors.textDim)),
              const SizedBox(height: 16),
              ThinProgress(entry.progress),
              const SizedBox(height: 18),
            ]),
          ),
          const SizedBox(width: 10),
        ]),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.load, required this.onOpen});
  final String title;
  final Future<Paged<Video>> Function() load;
  final void Function(Video) onOpen;

  @override
  Widget build(BuildContext context) => AsyncView<Paged<Video>>(
        compact: true,
        load: load,
        isEmpty: (p) => p.items.isEmpty,
        builder: (context, p) => RevealScope(
          child: Padding(
            padding: const EdgeInsets.only(top: 44),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 96),
                child: SectionHeader(title),
              ),
              HRow(
                height: 340,
                spacing: 14,
                perScreen: 4,
                padding: const EdgeInsets.symmetric(horizontal: 112),
                children: [
                  for (final v in p.items)
                    LandscapeCard(
                      width: 414,
                      title: v.show?.name ?? v.title,
                      image: v.thumbnail,
                      onSelect: () => onOpen(v),
                    ),
                ],
              ),
            ]),
          ),
        ),
      );
}

class _Grid extends StatelessWidget {
  const _Grid({super.key, required this.category, required this.onOpen});
  final Category category;
  final void Function(Video) onOpen;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(96, 44, 96, 0),
        child: AsyncView<Paged<Video>>(
          load: () => api.videos(category: category.slug, limit: 48),
          isEmpty: (p) => p.items.isEmpty,
          empty: const EmptyPanel('Aucune vidéo dans cette catégorie.'),
          // Une rangée de 4 par section : chaque rangée se cale en haut en descendant.
          // 4 cartes par rangée, largeur adaptée à la place disponible.
          builder: (context, p) => LayoutBuilder(builder: (context, box) {
            final w = ((box.maxWidth - 3 * 24) / 4).floorToDouble();
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var start = 0; start < p.items.length; start += 4)
                RevealScope(
                  alignment: 0,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final v in p.items.skip(start).take(4)) ...[
                        if (v != p.items[start]) const SizedBox(width: 24),
                        LandscapeCard(width: w, title: v.title, image: v.thumbnail, onSelect: () => onOpen(v)),
                      ],
                    ]),
                  ),
                ),
            ]);
          }),
        ),
      );
}
