import 'package:flutter/material.dart';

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
import '../widgets/focusable.dart';

/// Fiche d'un replay : « Reprendre à … » / « Depuis le début » + autres éditions.
class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key, required this.video});
  final Video video;

  /// Ouvre une vidéo : lecture directe dans le lecteur (reprise à la dernière position).
  static Future<void> open(BuildContext context, Video v) async {
    final r = AppSettings.instance.resume.value ? await ResumeStore.get(v.slug) : null;
    if (!context.mounted) return;
    await Go.video(context, v, startAt: r?.position);
  }

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  ResumeEntry? _resume;
  Show? _show;

  Video get v => widget.video;

  @override
  void initState() {
    super.initState();
    _loadResume();
    if (v.show != null) {
      api.show(v.show!.slug).then((s) {
        if (mounted) setState(() => _show = s);
      }).catchError((_) {});
    }
  }

  Future<void> _loadResume() async {
    final r = AppSettings.instance.resume.value ? await ResumeStore.get(v.slug) : null;
    if (mounted) setState(() => _resume = r);
  }

  Future<void> _play({bool fromStart = false}) async {
    await Go.video(context, v, startAt: fromStart ? null : _resume?.position);
    _loadResume();
  }

  @override
  Widget build(BuildContext context) {
    final category = _show?.categories.isNotEmpty == true ? _show!.categories.first.name : v.show?.name;
    final meta = [
      formatDuration(v.duration),
      'Français',
      'HD',
      frenchDate(v.publishedAt),
    ].where((s) => s.isNotEmpty).toList();
    final description = htmlToText(v.description ?? _show?.description);
    final r = _resume;
    return SubPage(
      okLabel: 'Lire le programme',
      child: SectionScroll(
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
                      [v.channel?.name, category].whereType<String>().join('  /  ').toUpperCase(),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w400),
                    ),
                    const SizedBox(height: 26),
                    Text(v.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w400, height: 1.1)),
                    const SizedBox(height: 22),
                    Text(meta.join('   •   '), style: const TextStyle(fontSize: 26, color: AppColors.textMuted)),
                    if (description.isNotEmpty && description != v.title) ...[
                      const SizedBox(height: 30),
                      Text(description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 28, color: AppColors.textDim, height: 1.45)),
                    ],
                    const SizedBox(height: 40),
                    RowFocusTrap(
                      remember: false,
                      child: Row(children: [
                        _ActionButton(
                          autofocus: true,
                          icon: Icons.play_arrow_outlined,
                          label: r != null ? 'Reprendre à ${clock(Duration(seconds: r.position))}' : 'Lecture',
                          onSelect: _play,
                        ),
                        const SizedBox(width: 26),
                        if (r != null)
                          _ActionButton(
                            icon: Icons.replay_rounded,
                            label: 'Depuis le début',
                            onSelect: () => _play(fromStart: true),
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
                  child: NetImage(v.thumbnail),
                ),
              ]),
            ),
          ),
          RevealScope(
            child: AsyncView<Paged<Video>>(
              compact: true,
              load: () =>
                  v.show != null ? api.videos(show: v.show!.slug, limit: 16) : api.videos(relatedTo: v.slug, limit: 16),
              isEmpty: (p) => p.items.where((x) => x.slug != v.slug).isEmpty,
              builder: (context, p) => Padding(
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
                      for (final o in p.items.where((x) => x.slug != v.slug))
                        LandscapeCard(
                          width: 414,
                          title: o.title,
                          image: o.thumbnail,
                          onSelect: () => Navigator.of(context)
                              .pushReplacement(MaterialPageRoute(builder: (_) => VideoScreen(video: o))),
                        ),
                    ],
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.onSelect, this.autofocus = false});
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
            Text(label, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w400)),
          ]),
        ),
      );
}
