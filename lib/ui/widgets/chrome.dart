import 'dart:ui' as ui;

import 'package:flutter/material.dart';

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

/// Barre de navigation supérieure (réglages, recherche, onglets, logo).
class TopNav extends StatelessWidget {
  const TopNav({
    super.key,
    required this.current,
    required this.onTab,
    required this.onSearch,
    required this.onSettings,
    required this.tabNodes,
    this.logo,
  });

  final AppTab current;
  final ValueChanged<AppTab> onTab;
  final VoidCallback onSearch;
  final VoidCallback onSettings;
  final Map<AppTab, FocusNode> tabNodes;
  final String? logo;

  @override
  Widget build(BuildContext context) {
    // Le focus reste dans le menu aux extrémités et y entre sur l'onglet actif.
    return RowFocusTrap(
      remember: false,
      preferred: tabNodes[current],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Design.gutter, 38, Design.gutter, 0),
        child: Row(children: [
          _RoundButton(
              icon: Icons.settings_outlined,
              onSelect: onSettings,
              selected: current == AppTab.settings,
              focusNode: tabNodes[AppTab.settings]),
          const SizedBox(width: 16),
          _RoundButton(
              icon: Icons.search_rounded,
              onSelect: onSearch,
              selected: current == AppTab.search,
              focusNode: tabNodes[AppTab.search]),
          const Spacer(),
          for (final t in mainTabs) ...[
            _NavItem(tab: t, selected: t == current, onSelect: () => onTab(t), focusNode: tabNodes[t]),
            if (t != mainTabs.last) const SizedBox(width: 18),
          ],
          const Spacer(),
          SizedBox(
            width: 150,
            height: 64,
            child: NetImage(logo, asset: Logos.crtv, fit: BoxFit.contain, placeholder: const _TextLogo()),
          ),
        ]),
      ),
    );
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
  const _Glass(
      {required this.focused,
      required this.selected,
      required this.radius,
      required this.child,
      this.width,
      this.padding});
  final bool focused;
  final bool selected;
  final BorderRadius radius;
  final Widget child;
  final double? width;
  final EdgeInsetsGeometry? padding;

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
          padding: padding,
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
          width: 60,
          radius: BorderRadius.circular(8),
          child: Icon(icon, size: 32, color: selected && !f ? AppColors.focus : AppColors.text),
        ),
      );
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected, required this.onSelect, this.focusNode});
  final AppTab tab;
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
          final color = selected && !f ? AppColors.focus : AppColors.text;
          return _Glass(
            focused: f,
            selected: selected,
            radius: BorderRadius.circular(8),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(tab.icon, size: 28, color: color),
              const SizedBox(width: 12),
              Text(tab.label, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w400, color: color)),
            ]),
          );
        },
      );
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
