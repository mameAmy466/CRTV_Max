import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Marque une zone (une section de l'accueil par ex.) à faire défiler en haut de l'écran
/// quand l'un de ses éléments prend le focus.
class RevealScope extends StatefulWidget {
  const RevealScope({super.key, required this.child, this.alignment = 0});
  final Widget child;

  /// 0 = haut de la zone aligné sur le haut du viewport.
  final double alignment;

  @override
  State<RevealScope> createState() => RevealScopeState();
}

class RevealScopeState extends State<RevealScope> {
  @override
  Widget build(BuildContext context) => widget.child;
}

/// Posée au-dessus du Scrollable horizontal d'une rangée ([HRow]) : quand l'élément
/// ciblé n'est pas entièrement visible, la rangée défile pour l'aligner sur la marge
/// gauche ([leading]) ; les éléments précédents sortent de l'écran et les suivants apparaissent.
class RowRevealStart extends InheritedWidget {
  const RowRevealStart({super.key, required this.leading, this.enabled = true, required super.child});
  final double leading;

  /// false : défilement minimal (rangées de filtres).
  final bool enabled;

  @override
  bool updateShouldNotify(RowRevealStart old) => old.leading != leading || old.enabled != enabled;
}

/// Élément sélectionnable à la télécommande (D-pad + OK), à la souris ou au toucher.
///
/// - OK / Entrée / Select déclenchent [onSelect] (via [ActivateIntent]).
/// - À la prise de focus, l'élément est révélé dans tous les Scrollables parents :
///   défilement minimal à l'horizontale, et alignement de la [RevealScope] englobante
///   à la verticale.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    required this.builder,
    this.onSelect,
    this.onFocus,
    this.autofocus = false,
    this.focusNode,
    this.reveal = true,
    this.outline = false,
  });

  final Widget Function(BuildContext context, bool focused) builder;

  /// Cartes : liseré de focus extérieur (coins 8 px, 5 px d'écart) via [FocusFrame].
  final bool outline;
  final VoidCallback? onSelect;
  final VoidCallback? onFocus;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool reveal;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  bool _focused = false;

  void _onFocusChange(bool f) {
    if (f == _focused) return;
    setState(() => _focused = f);
    if (f) {
      widget.onFocus?.call();
      if (widget.reveal) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
        // Seconde passe une fois l'animation d'agrandissement terminée (cartes « directs »).
        Future.delayed(const Duration(milliseconds: 260), () {
          if (mounted && _focused) _reveal(second: true);
        });
      }
    }
  }

  /// Vrai si la première passe a calé l'élément sur la marge gauche de sa rangée :
  /// la seconde passe le recale (les cartes voisines ont fini de changer de taille).
  bool _alignedInRow = false;

  void _reveal({bool second = false}) {
    if (!second) _alignedInRow = false;
    if (!mounted) return;
    final target = context.findRenderObject();
    if (target == null || !target.attached) return;
    final scope = context.findAncestorStateOfType<RevealScopeState>();
    const duration = Duration(milliseconds: 220);
    const curve = Curves.easeOutCubic;

    BuildContext ctx = context;
    ScrollableState? s = Scrollable.maybeOf(ctx);
    var first = true;
    while (s != null) {
      final axis = axisDirectionToAxis(s.axisDirection);
      final pos = s.position;
      final scopeRo = scope?.context.findRenderObject();
      final scopeInside =
          scope != null && scopeRo != null && scope.context.findAncestorStateOfType<ScrollableState>() == s;
      final rowStart = axis == Axis.horizontal ? s.context.getInheritedWidgetOfExactType<RowRevealStart>() : null;
      if (axis == Axis.vertical && scopeInside) {
        _revealPage(scopeRo, target, pos, scope.widget.alignment, duration, curve);
      } else if (rowStart != null && rowStart.enabled && target is RenderBox) {
        _revealInRow(target, pos, rowStart.leading, duration, curve, force: second && _alignedInRow);
      } else if (first && target is RenderBox && _revealWithFrame(target, pos, duration, curve)) {
        // Fait : défilement minimal qui garde aussi le cadre de focus extérieur visible.
      } else {
        pos.ensureVisible(target,
            duration: duration, curve: curve, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        pos.ensureVisible(target,
            duration: duration, curve: curve, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      }
      first = false;
      ctx = s.context;
      s = Scrollable.maybeOf(ctx);
    }
  }

  /// Défilement minimal dans la zone défilante la plus proche, en comptant le cadre de
  /// focus extérieur (sinon il est coupé au bord de la zone). Faux si non applicable.
  bool _revealWithFrame(RenderBox target, ScrollPosition pos, Duration duration, Curve curve) {
    final vp = RenderAbstractViewport.maybeOf(target);
    if (vp == null || !target.hasSize) return false;
    final rect = (Offset.zero & target.size).inflate(10);
    final top = vp.getOffsetToReveal(target, 0, rect: rect).offset;
    final bottom = vp.getOffsetToReveal(target, 1, rect: rect).offset;
    var to = pos.pixels;
    if (to > top) {
      to = top;
    } else if (to < bottom) {
      to = bottom;
    }
    to = to.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((to - pos.pixels).abs() > .5) pos.animateTo(to, duration: duration, curve: curve);
    return true;
  }

  /// Défilement vertical « écran par écran » : tant que la section est entièrement visible,
  /// la page ne bouge pas. Sinon, en descendant la section passe en haut de l'écran
  /// (écran suivant) ; en remontant, elle se cale en bas (écran précédent).
  void _revealPage(
      RenderObject section, RenderObject target, ScrollPosition pos, double alignment, Duration duration, Curve curve) {
    final viewport = RenderAbstractViewport.maybeOf(section);
    if (viewport == null || section is! RenderBox) {
      pos.ensureVisible(section, alignment: alignment, duration: duration, curve: curve);
      return;
    }
    final atTop = viewport.getOffsetToReveal(section, 0).offset;
    final top = atTop - pos.pixels;
    final bottom = top + section.size.height;
    final height = pos.viewportDimension;
    // Section visible (sa marge basse peut dépasser) et élément ciblé entier à l'écran : on ne bouge pas.
    if (top >= -1 && bottom <= height + 1) return;
    if (top >= -1 && target is RenderBox) {
      final tTop = viewport.getOffsetToReveal(target, 0).offset - pos.pixels;
      if (tTop + target.size.height <= height + 12) return;
    }
    final double to;
    if (top < 0 && section.size.height <= height) {
      to = viewport.getOffsetToReveal(section, 1).offset; // section en bas de l'écran
    } else {
      to = viewport.getOffsetToReveal(section, alignment).offset; // section en haut de l'écran
    }
    final clamped = to.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((clamped - pos.pixels).abs() < 1) return;
    pos.animateTo(clamped, duration: duration, curve: curve);
  }

  /// Rangée horizontale : si l'élément dépasse à droite ou à gauche, il est aligné
  /// sur la marge gauche (les précédents se cachent, les suivants s'affichent).
  void _revealInRow(RenderBox target, ScrollPosition pos, double leading, Duration duration, Curve curve,
      {bool force = false}) {
    final viewport = RenderAbstractViewport.maybeOf(target);
    if (viewport == null) return;
    final start = viewport.getOffsetToReveal(target, 0).offset; // offset qui place l'élément à x = 0
    final left = start - pos.pixels;
    final right = left + target.size.width;
    final width = pos.viewportDimension;
    if (!force && left >= leading - 1 && right <= width - leading + 1) return;
    _alignedInRow = true;
    final to = (start - leading).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((to - pos.pixels).abs() < 1) return;
    pos.animateTo(to, duration: duration, curve: curve);
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onSelect?.call();
          return null;
        }),
      },
      child: Focus(
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        onFocusChange: _onFocusChange,
        child: Builder(
          builder: (ctx) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Focus.of(ctx).requestFocus();
              widget.onSelect?.call();
            },
            child: widget.outline
                ? FocusFrame(focused: _focused, child: widget.builder(ctx, _focused))
                : widget.builder(ctx, _focused),
          ),
        ),
      ),
    );
  }
}

/// Cadre jaune de focus des maquettes.
class FocusFrame extends StatelessWidget {
  const FocusFrame({
    super.key,
    required this.focused,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 8,
    this.gap = 5,
  });

  final bool focused;
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  /// Espace entre la carte et le liseré de focus (le liseré est dessiné à l'extérieur,
  /// sans changer la taille de la carte).
  final double gap;

  @override
  Widget build(BuildContext context) {
    const width = 2.0;
    final out = gap + width;
    return Stack(clipBehavior: Clip.none, children: [
      Padding(padding: padding, child: child),
      Positioned(
        left: -out,
        top: -out,
        right: -out,
        bottom: -out,
        child: IgnorePointer(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: focused ? 1 : 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: const Color(0xFFFFD100), width: width),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Rangée d'éléments focusables pilotée à la télécommande.
///
/// - ← / → passent à l'élément voisin dans l'ordre visuel ; aux extrémités le focus
///   reste en place (pas de saut vers le reste de l'écran).
/// - En entrant dans la rangée (↑ / ↓), le focus va sur [preferred] s'il est fourni,
///   sinon sur le dernier élément visité ([remember]).
class RowFocusTrap extends StatefulWidget {
  const RowFocusTrap({
    super.key,
    required this.child,
    this.trapLeft = true,
    this.trapRight = true,
    this.remember = true,
    this.preferred,
  });

  final Widget child;
  final bool trapLeft;
  final bool trapRight;
  final bool remember;
  final FocusNode? preferred;

  @override
  State<RowFocusTrap> createState() => _RowFocusTrapState();
}

class _RowFocusTrapState extends State<RowFocusTrap> {
  final _node = FocusNode(debugLabel: 'row', canRequestFocus: false, skipTraversal: true);
  FocusNode? _last;
  bool _had = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusMoved);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusMoved);
    _node.dispose();
    super.dispose();
  }

  List<FocusNode> _items() {
    final l = _node.traversalDescendants.where((n) => n.canRequestFocus && n.context != null).toList();
    l.sort((a, b) => a.rect.left.compareTo(b.rect.left));
    return l;
  }

  void _onFocusMoved() {
    if (!mounted) return;
    final has = _node.hasFocus;
    final cur = FocusManager.instance.primaryFocus;
    if (has && !_had) {
      final target = widget.preferred ?? (widget.remember ? _last : null);
      if (target != null && target != cur && target.context != null && _items().contains(target)) {
        _had = true;
        target.requestFocus();
        return;
      }
    }
    if (has && cur != null) _last = cur;
    _had = has;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final right = e.logicalKey == LogicalKeyboardKey.arrowRight;
    final left = e.logicalKey == LogicalKeyboardKey.arrowLeft;
    if (!right && !left) return KeyEventResult.ignored;
    final items = _items();
    final cur = FocusManager.instance.primaryFocus;
    final i = cur == null ? -1 : items.indexOf(cur);
    if (i < 0) return KeyEventResult.ignored;
    final j = i + (right ? 1 : -1);
    if (j < 0) {
      // Bord gauche : entrée dans le menu latéral quand il existe.
      final escape = context.getInheritedWidgetOfExactType<EdgeEscape>();
      if (escape != null) {
        escape.onLeft();
        return KeyEventResult.handled;
      }
      return widget.trapLeft ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (j >= items.length) return widget.trapRight ? KeyEventResult.handled : KeyEventResult.ignored;
    items[j].requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(focusNode: _node, onKeyEvent: _onKey, child: widget.child);
}

/// Action du bord gauche du contenu (← sur le premier élément d'une rangée) :
/// ouvre le menu latéral.
class EdgeEscape extends InheritedWidget {
  const EdgeEscape({super.key, required this.onLeft, required super.child});
  final VoidCallback onLeft;

  @override
  bool updateShouldNotify(EdgeEscape old) => false;
}

/// Navigation verticale (↑ / ↓) de l'application.
///
/// Remplace la recherche géométrique par défaut de Flutter, qui bloque le focus quand
/// une rangée horizontale est défilée. Règles :
/// 1. on reste d'abord dans la même zone défilante verticale (la page), ligne par ligne,
///    ce qui fait défiler la page jusqu'en haut avant de rejoindre le menu ;
/// 2. on privilégie les éléments alignés horizontalement avec l'élément courant ;
/// 3. on prend la ligne la plus proche, puis l'élément le plus proche horizontalement ;
/// 4. sans élément dans la direction, le focus reste en place.
class TvVerticalNavigator extends StatelessWidget {
  const TvVerticalNavigator({super.key, required this.child});
  final Widget child;

  static ScrollableState? _vScroll(BuildContext ctx) {
    var s = ctx.findAncestorStateOfType<ScrollableState>();
    while (s != null) {
      if (axisDirectionToAxis(s.widget.axisDirection) == Axis.vertical) return s;
      s = s.context.findAncestorStateOfType<ScrollableState>();
    }
    return null;
  }

  static final _navKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
  };

  /// Focus perdu (aucun élément focalisé dans l'écran courant) : une touche de
  /// navigation le ramène sur le premier élément visible (le plus haut, puis le plus à gauche).
  static bool recover() {
    final cur = FocusManager.instance.primaryFocus;
    if (cur != null && cur is! FocusScopeNode) return false;
    final scope = cur as FocusScopeNode? ?? FocusManager.instance.rootScope;
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    final nodes = scope.traversalDescendants
        .where((n) =>
            n is! FocusScopeNode &&
            n.canRequestFocus &&
            !n.skipTraversal &&
            n.context != null &&
            !n.rect.isEmpty &&
            n.rect.top >= 0 &&
            screen.overlaps(n.rect))
        .toList();
    if (nodes.isEmpty) return false;
    nodes.sort((a, b) {
      final dy = a.rect.top.compareTo(b.rect.top);
      return dy != 0 ? dy : a.rect.left.compareTo(b.rect.left);
    });
    nodes.first.requestFocus();
    return true;
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (_navKeys.contains(e.logicalKey) && recover()) return KeyEventResult.handled;
    final up = e.logicalKey == LogicalKeyboardKey.arrowUp;
    final down = e.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!up && !down) return KeyEventResult.ignored;
    final cur = FocusManager.instance.primaryFocus;
    final scope = cur?.nearestScope;
    if (cur == null || cur.context == null || scope == null) return KeyEventResult.ignored;
    final r = cur.rect;

    final all = scope.traversalDescendants.where((n) {
      if (n == cur || !n.canRequestFocus || n.skipTraversal || n.context == null) return false;
      final c = n.rect;
      if (c.isEmpty) return false;
      return up ? c.bottom <= r.top + 1 : c.top >= r.bottom - 1;
    }).toList();
    if (all.isEmpty) return KeyEventResult.handled;

    final curScroll = _vScroll(cur.context!);
    // Dans une liste défilante : on reste d'abord dans la même liste.
    // Hors liste (menu du haut, écrans fixes) : simplement l'élément le plus proche.
    var group = curScroll == null ? all : all.where((n) => _vScroll(n.context!) == curScroll).toList();
    if (group.isEmpty) group = all;
    final band = group.where((n) => n.rect.left < r.right && n.rect.right > r.left).toList();
    if (band.isNotEmpty) group = band;

    double gap(FocusNode n) => up ? r.top - n.rect.bottom : n.rect.top - r.bottom;
    final g = group.map(gap).reduce(math.min);
    final line = group.where((n) => gap(n) <= g + 40).toList()
      ..sort((a, b) => (a.rect.center.dx - r.center.dx).abs().compareTo((b.rect.center.dx - r.center.dx).abs()));
    line.first.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(canRequestFocus: false, skipTraversal: true, onKeyEvent: _onKey, child: child);
}
