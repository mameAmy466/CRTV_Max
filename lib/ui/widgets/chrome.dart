import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logos.dart';
import '../theme.dart';
import 'common.dart';
import 'focusable.dart';

enum AppTab { home, live, audios, news, videos, guide, search, settings }

const mainTabs = [AppTab.home, AppTab.live, AppTab.audios, AppTab.news, AppTab.videos, AppTab.guide];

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

/// Menu : barre d'icônes verticale à gauche, réglages et recherche en haut à gauche,
/// logo en haut à droite.
///
/// - ← depuis le bord gauche du contenu : entre dans la barre sur l'onglet actif ;
/// - ↑ / ↓ dans la barre : la page change dès qu'une icône reçoit le focus ;
/// - ↑ depuis la première icône : réglages / recherche ;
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
  final _top = FocusNode(debugLabel: 'top-buttons', canRequestFocus: false, skipTraversal: true);

  /// Menu ouvert (focus dans la barre) : libellés visibles.
  bool _open = false;

  @override
  void dispose() {
    _rail.dispose();
    _top.dispose();
    super.dispose();
  }

  List<FocusNode> get _railNodes => [for (final t in mainTabs) widget.tabNodes[t]!];
  List<FocusNode> get _topNodes => [widget.tabNodes[AppTab.settings]!, widget.tabNodes[AppTab.search]!];

  FocusNode get _currentRail =>
      mainTabs.contains(widget.current) ? widget.tabNodes[widget.current]! : widget.tabNodes[mainTabs.first]!;

  KeyEventResult _railKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final nodes = _railNodes;
    final i = nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (i < 0) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowUp) {
      if (i > 0) {
        nodes[i - 1].requestFocus();
      } else {
        _topNodes.firstWhere((n) => widget.tabNodes[widget.current] == n, orElse: () => _topNodes.first).requestFocus();
      }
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

  KeyEventResult _topKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final nodes = _topNodes;
    final i = nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (i < 0) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (i > 0) nodes[i - 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      if (i < nodes.length - 1) {
        nodes[i + 1].requestFocus();
      } else {
        widget.onExit();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      // Vers le contenu de la page ouverte (réglages / recherche) ou vers la barre.
      if (widget.current == AppTab.settings || widget.current == AppTab.search) {
        widget.onExit();
      } else {
        _currentRail.requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    const left = Design.gutter + TopNav.railOffset + 11;
    return Stack(clipBehavior: Clip.none, children: [
      // Réglages + recherche
      Positioned(
        left: left,
        top: 40,
        child: Focus(
          focusNode: _top,
          onKeyEvent: _topKey,
          child: Row(children: [
            _RoundButton(
                icon: Icons.settings_outlined,
                onSelect: w.onSettings,
                selected: w.current == AppTab.settings,
                focusNode: w.tabNodes[AppTab.settings]),
            const SizedBox(width: 15),
            _RoundButton(
                icon: Icons.search_rounded,
                onSelect: w.onSearch,
                selected: w.current == AppTab.search,
                focusNode: w.tabNodes[AppTab.search]),
          ]),
        ),
      ),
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
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: _open ? 330 : 92,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                  decoration: BoxDecoration(
                    color: _open ? const Color(0xE60B1510) : const Color(0x8C0B1510),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x14FFFFFF)),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final t in mainTabs) ...[
                      _RailItem(
                          tab: t,
                          open: _open,
                          selected: t == w.current,
                          onSelect: () => w.onTab(t),
                          focusNode: w.tabNodes[t]),
                      if (t != mainTabs.last) const SizedBox(height: 6),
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

/// Fond « verre dépoli » des boutons du menu : flou de l'arrière-plan,
/// voile translucide et léger reflet, sans bordure.
class _Glass extends StatelessWidget {
  const _Glass({required this.focused, required this.selected, required this.radius, required this.child, this.width});
  final bool focused;
  final bool selected;
  final BorderRadius radius;
  final Widget child;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final List<Color> tint = focused
        ? const [Color(0x22FFFFFF), Color(0x14FFFFFF)]
        : selected
            ? const [Color(0x10FFFFFF), Color(0x08FFFFFF)]
            : const [Color(0x06FFFFFF), Color(0x02FFFFFF)];
    final glass = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: width,
          height: width ?? 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: tint),
          ),
          child: child,
        ),
      ),
    );
    // Au focus : trait rouge en bas du bouton.
    return Stack(children: [
      glass,
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: focused ? 1 : 0,
          child: Container(height: 2, color: AppColors.accent),
        ),
      ),
    ]);
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onSelect, this.selected = false, this.focusNode});
  final IconData icon;
  final VoidCallback onSelect;
  final bool selected;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TvFocusable(
        onSelect: onSelect,
        // La page change dès que le bouton reçoit le focus (pas besoin d'OK).
        onFocus: onSelect,
        focusNode: focusNode,
        reveal: false,
        builder: (_, f) => _Glass(
          focused: f,
          selected: selected,
          width: 68,
          radius: BorderRadius.circular(34),
          child: Icon(icon, size: 36, color: selected && !f ? AppColors.focus : AppColors.text),
        ),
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
            height: 72,
            decoration: BoxDecoration(
              color: f ? const Color(0x2EFFFFFF) : (selected && !open ? const Color(0x14FFFFFF) : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(children: [
              Row(children: [
                SizedBox(width: 70, child: Icon(tab.icon, size: 38, color: color)),
                Expanded(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: open ? 1 : 0,
                    child: Text(_title(tab.label),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: selected || f ? FontWeight.w600 : FontWeight.w400,
                          color: color,
                        )),
                  ),
                ),
              ]),
              // Repère de l'onglet ouvert
              Positioned(
                left: 0,
                top: 20,
                bottom: 20,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: selected ? 1 : 0,
                  child: Container(
                    width: 4,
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
