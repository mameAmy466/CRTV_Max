import 'package:flutter/material.dart';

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
  });

  final Widget Function(BuildContext context, bool focused) builder;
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
          if (mounted && _focused) _reveal();
        });
      }
    }
  }

  void _reveal() {
    if (!mounted) return;
    final target = context.findRenderObject();
    if (target == null || !target.attached) return;
    final scope = context.findAncestorStateOfType<RevealScopeState>();
    const duration = Duration(milliseconds: 220);
    const curve = Curves.easeOutCubic;

    BuildContext ctx = context;
    ScrollableState? s = Scrollable.maybeOf(ctx);
    while (s != null) {
      final axis = axisDirectionToAxis(s.axisDirection);
      final pos = s.position;
      final scopeRo = scope?.context.findRenderObject();
      final scopeInside = scope != null &&
          scopeRo != null &&
          scope.context.findAncestorStateOfType<ScrollableState>() == s;
      if (axis == Axis.vertical && scopeInside) {
        pos.ensureVisible(scopeRo,
            alignment: scope.widget.alignment,
            duration: duration,
            curve: curve);
      } else {
        pos.ensureVisible(target,
            duration: duration,
            curve: curve,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        pos.ensureVisible(target,
            duration: duration,
            curve: curve,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      }
      ctx = s.context;
      s = Scrollable.maybeOf(ctx);
    }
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
            child: widget.builder(ctx, _focused),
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
    this.radius = 2,
  });

  final bool focused;
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: focused ? const Color(0xFFFFD100) : Colors.transparent,
          width: 2,
        ),
      ),
      child: child,
    );
  }
}
