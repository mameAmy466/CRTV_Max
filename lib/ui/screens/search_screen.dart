import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../../models/models.dart';
import '../../utils/format.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/focusable.dart';
import 'shell.dart';
import 'video_screen.dart';

/// Recherche avec clavier virtuel adapté à la télécommande.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  Timer? _debounce;
  Future<List<SearchHit>>? _results;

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
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _results = _q.trim().length < 2 ? null : api.search(_q.trim()));
    });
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
          const Text('Que souhaitez-vous regarder ?', style: TextStyle(fontSize: 58, fontWeight: FontWeight.w400)),
          const SizedBox(height: 36),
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
              const SizedBox(width: 130),
              Expanded(child: _resultsView()),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _resultsView() {
    if (_results == null) {
      return const Align(
        alignment: Alignment.topLeft,
        child: Text('Saisissez au moins 2 caractères.', style: TextStyle(fontSize: 26, color: AppColors.textMuted)),
      );
    }
    return FutureBuilder<List<SearchHit>>(
      future: _results,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Align(alignment: Alignment.topCenter, child: CircularProgressIndicator(color: AppColors.focus));
        }
        final hits = snap.data ?? const <SearchHit>[];
        if (hits.isEmpty) {
          return Text(snap.hasError ? 'La recherche a échoué.' : 'Aucun résultat pour « $_q ».',
              style: const TextStyle(fontSize: 26, color: AppColors.textMuted));
        }
        final big = hits.take(2).toList();
        final rest = hits.skip(2).toList();
        return SingleChildScrollView(
          clipBehavior: Clip.none,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Résultats · ${hits.length} résultat${hits.length > 1 ? 's' : ''}',
                style: const TextStyle(fontSize: 31, fontWeight: FontWeight.w400)),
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
          Text(d.meta, style: const TextStyle(fontSize: 25, color: AppColors.textDim)),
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
          SizedBox(width: 184, child: NetImage(d.image)),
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
                  Text(d.meta, style: const TextStyle(fontSize: 25, color: AppColors.textDim)),
                ]),
          ),
        ]),
      ),
    );
  }
}
