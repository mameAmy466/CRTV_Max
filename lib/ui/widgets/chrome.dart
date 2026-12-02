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
            if (t != mainTabs.last) const SizedBox(width: 30),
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

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onSelect, this.selected = false, this.focusNode});
  final IconData icon;
  final VoidCallback onSelect;
  final bool selected;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TvFocusable(
        onSelect: onSelect,
        focusNode: focusNode,
        reveal: false,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: f ? Colors.white : (selected ? const Color(0xFF2A1416) : AppColors.navItem),
            border: Border.all(
                color: f ? AppColors.focus : (selected ? AppColors.accent : const Color(0x22FFFFFF)), width: f ? 2 : 1),
          ),
          child: Icon(icon, size: 32, color: f ? Colors.black : (selected ? AppColors.accent : AppColors.text)),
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
        reveal: false,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: f ? Colors.white : AppColors.navItem,
            border: Border(
              bottom: BorderSide(color: selected ? AppColors.accent : Colors.transparent, width: 2),
            ),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(tab.icon, size: 28, color: f ? Colors.black : AppColors.text),
            const SizedBox(width: 14),
            Text(tab.label,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w400,
                  color: f ? Colors.black : AppColors.text,
                )),
          ]),
        ),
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
