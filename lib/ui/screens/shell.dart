import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_data.dart';
import '../theme.dart';
import '../widgets/chrome.dart';
import '../widgets/common.dart';
import 'audios_screen.dart';
import 'guide_screen.dart';
import 'home_screen.dart';
import 'live_screen.dart';
import 'news_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'videos_screen.dart';

/// Coque principale : barre de navigation fixe + écran de l'onglet courant.
///
/// Touche Retour : depuis le contenu → remonte sur l'onglet actif ;
/// depuis la barre → revient à l'accueil, puis quitte l'application.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppTab _tab = AppTab.home;
  final _navNode = FocusNode(debugLabel: 'nav', canRequestFocus: false, skipTraversal: true);
  late final Map<AppTab, FocusNode> _tabNodes = {
    for (final t in AppTab.values) t: FocusNode(debugLabel: 'tab-${t.name}'),
  };

  @override
  void dispose() {
    _navNode.dispose();
    for (final n in _tabNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _select(AppTab t) {
    if (t == _tab) return;
    setState(() => _tab = t);
  }

  void _onBack() {
    if (!_navNode.hasFocus) {
      _tabNodes[_tab]!.requestFocus();
    } else if (_tab != AppTab.home) {
      setState(() => _tab = AppTab.home);
      _tabNodes[AppTab.home]!.requestFocus();
    } else {
      SystemNavigator.pop();
    }
  }

  Widget _body() {
    switch (_tab) {
      case AppTab.home:
        return const HomeScreen();
      case AppTab.live:
        return const LiveScreen();
      case AppTab.audios:
        return const AudiosScreen();
      case AppTab.news:
        return const NewsListScreen();
      case AppTab.videos:
        return const VideosScreen();
      case AppTab.guide:
        return const GuideScreen();
      case AppTab.search:
        return const SearchScreen();
      case AppTab.settings:
        return const SettingsScreen();
    }
  }

  ({String ok, bool right}) get _hints => switch (_tab) {
        AppTab.home => (ok: 'Regarder la chaîne', right: true),
        AppTab.live => (ok: 'Plein écran', right: false),
        AppTab.audios => (ok: 'Sélectionner', right: false),
        AppTab.news => (ok: 'Lire', right: false),
        AppTab.videos => (ok: 'Voir le programme', right: false),
        AppTab.guide => (ok: 'Regarder', right: false),
        AppTab.search => (ok: 'Saisir / Ouvrir', right: false),
        AppTab.settings => (ok: 'Modifier', right: false),
      };

  @override
  Widget build(BuildContext context) {
    final hints = _hints;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: AppBackground(
          child: Stack(children: [
            Positioned.fill(
              child: KeyedSubtree(key: ValueKey(_tab), child: _body()),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Focus(
                focusNode: _navNode,
                child: TopNav(
                  current: _tab,
                  tabNodes: _tabNodes,
                  logo: AppData.logo,
                  onTab: _select,
                  onSearch: () => _select(AppTab.search),
                  onSettings: () => _select(AppTab.settings),
                ),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 130,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x000C1410), Color(0xF20C1410)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: hints.right ? null : Design.gutter - 10,
              right: hints.right ? Design.gutter - 40 : null,
              bottom: 34,
              child: IgnorePointer(child: KeyHints(okLabel: hints.ok)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Zone de contenu d'un onglet : découpée sous la barre de navigation.
class TabBody extends StatelessWidget {
  const TabBody({super.key, required this.child, this.top = Design.navHeight});
  final Widget child;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: ClipRect(child: child),
      );
}
