import 'dart:async';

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
import 'video_screen.dart';

/// Recherche avec clavier virtuel adapté à la télécommande.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

/// Onglets de la recherche.
enum _Kind { articles, videos, podcasts }

extension on _Kind {
  String get label => const {_Kind.articles: 'Articles', _Kind.videos: 'Vidéos', _Kind.podcasts: 'Podcasts'}[this]!;
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  _Kind _kind = _Kind.videos;
  Timer? _debounce;
  late Future<List<SearchHit>> _results = _suggest();

  /// Sans saisie : les derniers contenus de l'onglet, pour ne jamais laisser la page vide.
  bool get _suggesting => _q.trim().length < 2;

  static const _keys = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
  ];

  void _set(String q) {
    setState(() => _q = q);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _run);
  }

  void _run() {
    if (!mounted) return;
    final q = _q.trim();
    setState(() => _results = q.length < 2 ? _suggest() : _search(q));
  }

  Future<List<SearchHit>> _suggest() async {
    switch (_kind) {
      case _Kind.articles:
        final p = await api.news(limit: 12);
        return [for (final n in p.items) SearchHit('news', n)];
      case _Kind.videos:
        final p = await api.videos(limit: 12);
        return [for (final v in p.items) SearchHit('video', v)];
      case _Kind.podcasts:
        final p = await api.audios(limit: 12);
        return [for (final a in p.items) SearchHit('audio', a)];
    }
  }

  Future<List<SearchHit>> _search(String q) async {
    switch (_kind) {
      case _Kind.articles:
        // Les articles viennent du site d'actualités (WordPress).
        final p = await api.news(search: q, limit: 20);
        return [for (final n in p.items) SearchHit('news', n)];
      case _Kind.videos:
        return api.search(q, types: const ['video', 'show']);
      case _Kind.podcasts:
        return api.search(q, types: const ['audio']);
    }
  }

  void _setKind(_Kind k) {
    if (k == _kind) return;
    setState(() => _kind = k);
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _open(SearchHit h) {
    switch (h.item) {
      case final Video v:
        VideoScreen.open(context, v);
      case final Show s:
        Go.show(context, s.slug, preview: s);
      case final Audio a:
        Go.audio(context, a);
      case final News n:
        Go.news(context, n);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TabBody(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(96, 10, 96, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Que souhaitez-vous regarder ?',
                  maxLines: 1, style: TextStyle(fontSize: 58, fontWeight: FontWeight.w500)),
            ),
            RowFocusTrap(
              child: Row(children: [
                for (final k in _Kind.values) ...[
                  if (k != _Kind.values.first) const SizedBox(width: 24),
                  _KindTab(label: k.label, selected: k == _kind, onSelect: () => _setKind(k)),
                ],
              ]),
            ),
          ]),
          const SizedBox(height: 30),
          Container(
            height: 80,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(color: const Color(0xFF13261C), borderRadius: BorderRadius.circular(4)),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 34),
              const SizedBox(width: 26),
              Expanded(
                child: Text(
                  _q.isEmpty ? 'Titre, émission, présentateur…' : _q.toLowerCase(),
                  style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w500,
                      color: _q.isEmpty ? AppColors.textMuted : AppColors.text),
                ),
              ),
              Text('${_q.length} caractère${_q.length > 1 ? 's' : ''}',
                  style: const TextStyle(fontSize: 24, color: AppColors.textDim)),
              const SizedBox(width: 100),
            ]),
          ),
          const SizedBox(height: 36),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Le clavier se réduit si la hauteur disponible manque (jamais de débordement).
              SizedBox(
                width: 590,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 590,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Saisir votre recherche', style: TextStyle(fontSize: 31, fontWeight: FontWeight.w400)),
                      const SizedBox(height: 28),
                      Wrap(spacing: 12, runSpacing: 12, children: [
                        for (var i = 0; i < _keys.length; i++)
                          _Key(
                              label: _keys[i],
                              width: 88,
                              autofocus: i == 0,
                              onSelect: () => _set(_q + _keys[i].toLowerCase())),
                      ]),
                      const SizedBox(height: 32),
                      Row(children: [
                        _Key(label: 'Espace', width: 288, alignLeft: true, onSelect: () => _set('$_q ')),
                        const SizedBox(width: 12),
                        _Key(
                          label: 'Effacer',
                          icon: Icons.backspace_outlined,
                          width: 288,
                          onSelect: () => _set(_q.isEmpty ? '' : _q.substring(0, _q.length - 1)),
                        ),
                      ]),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 66),
              Expanded(child: _resultsView()),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _resultsView() {
    return FutureBuilder<List<SearchHit>>(
      future: _results,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SkeletonList(count: 5, itemHeight: 104);
        }
        final hits = snap.data ?? const <SearchHit>[];
        if (hits.isEmpty) {
          return Text(
              snap.hasError
                  ? (_suggesting ? 'Impossible de charger les ${_kind.label.toLowerCase()}.' : 'La recherche a échoué.')
                  : _suggesting
                      ? 'Aucun contenu dans ${_kind.label}.'
                      : 'Aucun résultat dans ${_kind.label} pour « $_q ».',
              style: const TextStyle(fontSize: 26, color: AppColors.textMuted));
        }
        final big = hits.take(2).toList();
        final rest = hits.skip(2).toList();
        // Défilement coupé à la zone des résultats (les cartes ne passent plus sur le
        // champ de recherche) ; marge de 8 px pour que le cadre de focus reste entier.
        return SingleChildScrollView(
          clipBehavior: Clip.hardEdge,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                _suggesting
                    ? '${_kind.label} · À découvrir'
                    : '${_kind.label} · ${hits.length} résultat${hits.length > 1 ? 's' : ''}',
                style: const TextStyle(fontSize: 31, fontWeight: FontWeight.w500)),
            const SizedBox(height: 28),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < big.length; i++) ...[
                if (i > 0) const SizedBox(width: 24),
                Expanded(child: _BigHit(hit: big[i], onSelect: () => _open(big[i]))),
              ],
              if (big.length == 1) const Expanded(child: SizedBox()),
            ]),
            for (final h in rest) ...[
              const SizedBox(height: 16),
              _RowHit(hit: h, onSelect: () => _open(h)),
            ],
          ]),
        );
      },
    );
  }
}

({String title, String? image, String meta}) _describe(SearchHit h) => switch (h.item) {
      final Video v => (
          title: v.title,
          image: v.thumbnail,
          meta: [v.show?.name, 'Replay'].whereType<String>().join(' · ')
        ),
      final Show s => (
          title: s.title,
          image: s.landscapeImage,
          meta: [s.channel?.name, s.isRadio ? 'Émission radio' : 'Émission'].whereType<String>().join(' · ')
        ),
      final Audio a => (
          title: a.title,
          image: a.thumbnail,
          meta: [a.channel?.name, 'Audio'].whereType<String>().join(' · ')
        ),
      final News n => (
          title: n.title,
          image: n.image,
          meta: ['Actualité', shortDate(n.publishedAt)].where((s) => s.isNotEmpty).join(' · ')
        ),
      _ => (title: '', image: null, meta: ''),
    };

class _Key extends StatelessWidget {
  const _Key(
      {required this.label,
      required this.width,
      required this.onSelect,
      this.icon,
      this.autofocus = false,
      this.alignLeft = false});
  final String label;
  final double width;
  final VoidCallback onSelect;
  final IconData? icon;
  final bool autofocus;
  final bool alignLeft;

  @override
  Widget build(BuildContext context) => TvFocusable(
        autofocus: autofocus,
        onSelect: onSelect,
        reveal: false,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          width: width,
          height: 56,
          padding: EdgeInsets.symmetric(horizontal: alignLeft ? 30 : 0),
          alignment: alignLeft ? Alignment.centerLeft : Alignment.center,
          decoration: BoxDecoration(
            color: f ? const Color(0xFF0A120E) : (width > 100 ? const Color(0xFF1A4030) : const Color(0xFF13261C)),
            borderRadius: BorderRadius.circular(4),
            // Touches serrées : bordure intérieure (le cadre extérieur déborderait sur les voisines).
            border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 28), const SizedBox(width: 12)],
            Text(label, style: TextStyle(fontSize: width > 100 ? 29 : 32, fontWeight: FontWeight.w400)),
          ]),
        ),
      );
}

class _BigHit extends StatelessWidget {
  const _BigHit({required this.hit, required this.onSelect});
  final SearchHit hit;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final d = _describe(hit);
    return TvFocusable(
      onSelect: onSelect,
      builder: (_, f) => FocusFrame(
        focused: f,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(aspectRatio: 16 / 9, child: NetImage(d.image)),
          const SizedBox(height: 18),
          Text(d.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w400)),
          const SizedBox(height: 10),
          Text(d.meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 25, color: AppColors.textDim)),
          const SizedBox(height: 6),
        ]),
      ),
    );
  }
}

class _RowHit extends StatelessWidget {
  const _RowHit({required this.hit, required this.onSelect});
  final SearchHit hit;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final d = _describe(hit);
    return TvFocusable(
      outline: true,
      onSelect: onSelect,
      builder: (_, f) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: 104,
        decoration: BoxDecoration(
          color: AppColors.card,
        ),
        child: Row(children: [
          SizedBox(width: 184, height: 104, child: NetImage(d.image)),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w400)),
                  const SizedBox(height: 8),
                  Text(d.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 25, color: AppColors.textDim)),
                ]),
          ),
        ]),
      ),
    );
  }
}

/// Onglet Articles / Vidéos / Podcasts : fond vert quand il est choisi.
class _KindTab extends StatelessWidget {
  const _KindTab({required this.label, required this.selected, required this.onSelect});
  final String label;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => TvFocusable(
        outline: true,
        reveal: false,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF1A4030) : const Color(0x0DFFFFFF),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 26,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                  color: selected || f ? AppColors.text : AppColors.textMuted)),
        ),
      );
}
