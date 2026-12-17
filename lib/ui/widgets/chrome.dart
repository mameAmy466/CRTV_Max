import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logos.dart';
import '../theme.dart';
import 'common.dart';
import 'focusable.dart';

enum AppTab { home, live, audios, news, videos, guide, search, settings }

const mainTabs = [AppTab.home, AppTab.live, AppTab.audios, AppTab.news, AppTab.videos, AppTab.guide];

/// Onglets de la barre latérale : recherche en haut, pages, puis réglages en bas.
const railTabs = [AppTab.search, ...mainTabs, AppTab.settings];

extension AppTabX on AppTab {
  String get label => const {
        AppTab.home: 'ACCUEIL',
        AppTab.live: 'LES DIRECTS',
        AppTab.audios: 'AUDIOS',
        AppTab.news: 'INFOS',
        AppTab.videos: 'VIDÉOS',
        AppTab.guide: 'GUIDE TV',
        AppTab.search: 'RECHERCHE',
        AppTab.settings: 'RÉGLAGES',
      }[this]!;

  IconData get icon => const {
        AppTab.home: Icons.home_outlined,
        AppTab.live: Icons.sensors_rounded,
        AppTab.audios: Icons.mic_none_rounded,
        AppTab.news: Icons.newspaper_outlined,
        AppTab.videos: Icons.smart_display_outlined,
        AppTab.guide: Icons.live_tv_outlined,
        AppTab.search: Icons.search_rounded,
        AppTab.settings: Icons.settings_outlined,
      }[this]!;
}

/// Menu : barre d'icônes verticale à gauche (recherche, pages, réglages),
/// logo en haut à droite.
///
/// - ← depuis le bord gauche du contenu : entre dans la barre sur l'onglet actif ;
/// - ↑ / ↓ dans la barre : la page change dès qu'une icône reçoit le focus ;
/// - → : retour au contenu ([onExit]).
class TopNav extends StatefulWidget {
  const TopNav({
    super.key,
    required this.current,
    required this.onTab,
    required this.onSearch,
    required this.onSettings,
    required this.tabNodes,
    required this.onExit,
    this.logo,
  });

  final AppTab current;
  final ValueChanged<AppTab> onTab;
  final VoidCallback onSearch;
  final VoidCallback onSettings;
  final VoidCallback onExit;
  final Map<AppTab, FocusNode> tabNodes;
  final String? logo;

  /// Décalage du contenu vers la droite pour laisser la place à la barre.
  static const double railOffset = 70;

  @override
  State<TopNav> createState() => _TopNavState();
}

class _TopNavState extends State<TopNav> {
  final _rail = FocusNode(debugLabel: 'rail', canRequestFocus: false, skipTraversal: true);

  /// Menu ouvert (focus dans la barre) : libellés visibles.
  bool _open = false;

  @override
  void dispose() {
    _rail.dispose();
    super.dispose();
  }

  List<FocusNode> get _railNodes => [for (final t in railTabs) widget.tabNodes[t]!];

  KeyEventResult _railKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final nodes = _railNodes;
    final i = nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (i < 0) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowUp) {
      if (i > 0) nodes[i - 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      if (i < nodes.length - 1) nodes[i + 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      widget.onExit();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Stack(clipBehavior: Clip.none, children: [
      // Logo
      Positioned(
        right: TopNav.railOffset,
        top: 40,
        child: SizedBox(
          width: 150,
          height: 70,
          child: NetImage(w.logo, asset: Logos.crtv, fit: BoxFit.contain, placeholder: const _TextLogo()),
        ),
      ),
      // Voile sombre derrière le menu ouvert : les libellés restent lisibles.
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: 820,
        child: IgnorePointer(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: _open ? 1 : 0,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [Color(0xF2050906), Color(0xB3050906), Color(0x00050906)], stops: [0, .45, 1]),
              ),
            ),
          ),
        ),
      ),
      // Barre d'onglets verticale : icônes seules, s'ouvre avec les libellés au focus.
      Positioned(
        left: 28,
        top: 0,
        bottom: 0,
        child: Center(
          child: Focus(
            focusNode: _rail,
            onKeyEvent: _railKey,
            onFocusChange: (f) => setState(() => _open = f),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: _open ? 260 : 80,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _open ? const Color(0xE60B1510) : const Color(0x8C0B1510),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x14FFFFFF)),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final t in railTabs) ...[
                      _RailItem(
                          tab: t,
                          open: _open,
                          selected: t == w.current,
                          onSelect: () => w.onTab(t),
                          focusNode: w.tabNodes[t]),
                      // Séparateur fin entre la recherche, les pages et les réglages.
                      if (t == AppTab.search || t == mainTabs.last)
                        Container(
                            height: 1,
                            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                            color: const Color(0x1FFFFFFF))
                      else if (t != railTabs.last)
                        const SizedBox(height: 4),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _TextLogo extends StatelessWidget {
  const _TextLogo();
  @override
  Widget build(BuildContext context) => const Center(
        child: Text('CRTV', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w400, color: AppColors.focus)),
      );
}

/// Onglet de la barre verticale.
/// - onglet ouvert : icône jaune et trait rouge à gauche ;
/// - focus : fond clair arrondi, icône et libellé blancs.
class _RailItem extends StatelessWidget {
  const _RailItem(
      {required this.tab, required this.open, required this.selected, required this.onSelect, this.focusNode});
  final AppTab tab;
  final bool open;
  final bool selected;
  final VoidCallback onSelect;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TvFocusable(
        focusNode: focusNode,
        onSelect: onSelect,
        // La page change dès que l'onglet reçoit le focus (pas besoin d'OK).
        onFocus: onSelect,
        reveal: false,
        builder: (_, f) {
          final color = f ? AppColors.text : (selected ? AppColors.focus : AppColors.textMuted);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 62,
            decoration: BoxDecoration(
              color: f ? const Color(0x2EFFFFFF) : (selected && !open ? const Color(0x14FFFFFF) : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(alignment: Alignment.centerLeft, children: [
              Row(children: [
                SizedBox(width: 62, child: Icon(tab.icon, size: 32, color: color)),
                Expanded(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: open ? 1 : 0,
                    child: Text(_title(tab.label),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: selected || f ? FontWeight.w600 : FontWeight.w400,
                          color: color,
                        )),
                  ),
                ),
              ]),
              // Repère de l'onglet ouvert
              Positioned(
                left: 0,
                top: 17,
                bottom: 17,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: selected ? 1 : 0,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
            ]),
          );
        },
      );

  static String _title(String s) => s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ')
      .replaceAll('Tv', 'TV');
}

/// Aide télécommande en bas à droite.
class KeyHints extends StatelessWidget {
  const KeyHints({super.key, this.okLabel = 'Regarder la chaîne', this.backLabel = 'Retour'});
  final String okLabel;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 22, color: AppColors.textDim);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Text('↑ ↓ ← →', style: style),
      const SizedBox(width: 18),
      const Text('Naviguer', style: style),
      const SizedBox(width: 30),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(border: Border.all(color: AppColors.textDim), borderRadius: BorderRadius.circular(3)),
        child: const Text('OK', style: style),
      ),
      const SizedBox(width: 10),
      Text(okLabel, style: style),
      const SizedBox(width: 30),
      const Icon(Icons.undo_rounded, size: 24, color: AppColors.textDim),
      const SizedBox(width: 14),
      Text(backLabel, style: style),
    ]);
  }
}

/// Mise en page des écrans secondaires (sans barre d'onglets) : titre + bouton retour.
class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.child, this.okLabel = 'Lire'});
  final Widget child;
  final String okLabel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: Stack(children: [
          Positioned(left: 0, right: 0, top: 0, bottom: Design.hintsHeight, child: ClipRect(child: child)),
          Positioned(left: Design.gutter - 10, bottom: 34, child: KeyHints(okLabel: okLabel)),
        ]),
      ),
    );
  }
}
