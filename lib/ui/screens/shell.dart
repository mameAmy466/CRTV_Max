import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_data.dart';
import '../../services/background_open.dart';
import '../../services/radio_player.dart';
import '../actions.dart';
import '../theme.dart';
import '../widgets/chrome.dart';
import '../widgets/common.dart';
import '../widgets/focusable.dart';
import '../widgets/mini_player.dart';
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
    for (final t in AppTab.values) t: FocusNode(debugLabel: 'tab-${t.name}', skipTraversal: true),
  };

  /// Mini-lecteur radio (en bas à droite, hors onglet Audios).
  /// Zone de contenu (sous le menu) : sert à trouver le premier élément pour « Retour ».
  final _contentNode = FocusNode(debugLabel: 'content', canRequestFocus: false, skipTraversal: true);
  final _barNode = FocusNode(debugLabel: 'mini-player', canRequestFocus: false, skipTraversal: true);
  final _radio = RadioPlayer.instance;

  /// Dernier élément focalisé dans le contenu : ↑ depuis le mini-lecteur y revient.
  FocusNode? _lastContent;

  bool get _showBar => _radio.active && _tab != AppTab.audios;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_trackFocus);
    _radio.addListener(_onRadio);
    HardwareKeyboard.instance.addHandler(_mediaKey);
    HardwareKeyboard.instance.addHandler(_noFocusKey);
  }

  void _trackFocus() {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || _barNode.hasFocus || _navNode.hasFocus) return;
    if (f.context != null && f.context!.findAncestorStateOfType<_ShellState>() == this) _lastContent = f;
  }

  void _onRadio() {
    // Première lecture radio : autorisation pour rouvrir l'app depuis la carte du téléviseur.
    if (_radio.playing) BackgroundOpen.askOnce(context);
    // Mini-lecteur fermé alors qu'il avait le focus : retour au contenu.
    if (!_radio.active && _barNode.hasFocus) _leaveBar();
    if (mounted) setState(() {});
  }

  void _leaveBar() {
    final last = _lastContent;
    if (last != null && (last.context?.mounted ?? false) && last.canRequestFocus) {
      last.requestFocus();
    } else {
      _tabNodes[_tab]!.requestFocus();
    }
  }

  /// Touches média de la télécommande : contrôlent la radio quand aucun lecteur n'est ouvert.
  /// Page encore en chargement (squelette, rien de focalisable) : les flèches
  /// donnent le focus au menu.
  bool _noFocusKey(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.arrowLeft &&
        k != LogicalKeyboardKey.arrowRight &&
        k != LogicalKeyboardKey.arrowUp &&
        k != LogicalKeyboardKey.arrowDown) {
      return false;
    }
    final cur = FocusManager.instance.primaryFocus;
    if (cur != null && cur is! FocusScopeNode) return false;
    if (_firstContent() != null) return false;
    _tabNodes[_tab]!.requestFocus();
    return true;
  }

  bool _mediaKey(KeyEvent e) {
    if (e is! KeyDownEvent || !_radio.active) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _radio.toggle();
      return true;
    }
    if (k == LogicalKeyboardKey.mediaStop) {
      _radio.stop();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_trackFocus);
    _radio.removeListener(_onRadio);
    HardwareKeyboard.instance.removeHandler(_mediaKey);
    HardwareKeyboard.instance.removeHandler(_noFocusKey);
    _tabTimer?.cancel();
    _contentNode.dispose();
    _barNode.dispose();
    _navNode.dispose();
    for (final n in _tabNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  /// Changement d'onglet : immédiat au focus du menu, avec un court délai pour ne pas
  /// charger chaque page traversée quand on parcourt le menu rapidement.
  Timer? _tabTimer;

  void _select(AppTab t) {
    _tabTimer?.cancel();
    if (t == _tab) return;
    _tabTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted && t != _tab) {
        _lastContent = null;
        setState(() => _tab = t);
      }
    });
  }

  /// Retour (aucun passage par le menu) :
  /// - mini-lecteur → contenu ;
  /// - autre onglet → page d'accueil ;
  /// - accueil plus bas que le premier élément → haut de l'accueil ;
  /// - haut de l'accueil → quitte l'application.
  void _onBack() {
    _tabTimer?.cancel();
    if (_barNode.hasFocus) {
      _leaveBar();
    } else if (_tab != AppTab.home) {
      setState(() => _tab = AppTab.home);
      _focusFirstContent();
    } else {
      final first = _firstContent();
      final cur = FocusManager.instance.primaryFocus;
      if (first != null && cur != first && !_navNode.hasFocus) {
        first.requestFocus();
      } else {
        SystemNavigator.pop();
      }
    }
  }

  /// Premier élément focalisable du contenu (le plus haut, puis le plus à gauche).
  FocusNode? _firstContent() {
    final nodes = _contentNode.traversalDescendants
        .where((n) => n.canRequestFocus && !n.skipTraversal && n.context != null && !n.rect.isEmpty)
        .toList();
    if (nodes.isEmpty) return null;
    nodes.sort((a, b) {
      final dy = a.rect.top.compareTo(b.rect.top);
      return dy != 0 ? dy : a.rect.left.compareTo(b.rect.left);
    });
    return nodes.first;
  }

  void _focusFirstContent([int tries = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final first = _firstContent();
      if (first != null) {
        first.requestFocus();
      } else if (tries < 20) {
        // Contenu encore en chargement : on réessaie.
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) _focusFirstContent(tries + 1);
        });
      } else {
        _tabNodes[_tab]!.requestFocus();
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// ← sans voisin à gauche dans le contenu : entre dans le menu.
  KeyEventResult _contentKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final cur = FocusManager.instance.primaryFocus;
    if (cur != null && cur.focusInDirection(TraversalDirection.left)) return KeyEventResult.handled;
    _enterNav();
    return KeyEventResult.handled;
  }

  /// Entrée dans le menu : sur l'onglet actif (la page ne change pas).
  void _enterNav() {
    _tabTimer?.cancel();
    _tabNodes[_tab]!.requestFocus();
  }

  /// Sortie du menu (→) : dernier élément du contenu, sinon le premier.
  void _leaveNav() {
    final last = _lastContent;
    if (last != null && (last.context?.mounted ?? false) && last.canRequestFocus) {
      last.requestFocus();
    } else {
      _focusFirstContent();
    }
  }

  /// « Ouvrir » sur le mini-lecteur :
  /// - direct radio → lecteur plein écran de la station ;
  /// - replay radio → page Audios, focus sur le lecteur (Écouter / Pause).
  void _openRadio() {
    final t = _radio.track;
    if (t == null) return;
    _tabTimer?.cancel();
    if (t.live && t.id.startsWith('l:')) {
      Go.channelSlug(context, t.id.substring(2), channelName: t.channelName, radio: true);
      return;
    }
    _lastContent = null;
    setState(() => _tab = AppTab.audios);
    _focusFirstContent();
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
        AppTab.live => (ok: 'Choisir la chaîne', right: false),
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
    final bar = _showBar;
    // Avec le mini-lecteur à droite, l'aide passe à gauche.
    final hintsRight = hints.right && !bar;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: AppBackground(
          child: Stack(children: [
            Positioned.fill(
              child: Focus(
                focusNode: _contentNode,
                onKeyEvent: _contentKey,
                child: EdgeEscape(onLeft: _enterNav, child: KeyedSubtree(key: ValueKey(_tab), child: _body())),
              ),
            ),
            Positioned.fill(
              child: Focus(
                focusNode: _navNode,
                child: TopNav(
                  onExit: _leaveNav,
                  current: _tab,
                  tabNodes: _tabNodes,
                  logo: AppData.logo,
                  onTab: _select,
                  onSearch: () => _select(AppTab.search),
                  onSettings: () => _select(AppTab.settings),
                ),
              ),
            ),
            Positioned(
              left: hintsRight ? null : Design.gutter + TopNav.railOffset - 10,
              right: hintsRight ? Design.gutter - 40 : null,
              bottom: 34,
              child: IgnorePointer(child: KeyHints(okLabel: hints.ok)),
            ),
            if (bar)
              Positioned(
                right: Design.gutter - 40,
                bottom: 12,
                child: Focus(
                  focusNode: _barNode,
                  child: MiniPlayerBar(
                    onLeaveUp: _leaveBar,
                    onOpen: _openRadio,
                  ),
                ),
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
        padding: EdgeInsets.only(top: top, bottom: Design.hintsHeight, left: TopNav.railOffset),
        child: ClipRect(child: child),
      );
}
