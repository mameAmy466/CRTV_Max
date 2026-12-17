import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../api/tve_api.dart';
import '../theme.dart';
import 'focusable.dart';
import 'skeleton.dart';

/// Met l'application à l'échelle d'un canevas 1920×1080 quelle que soit la résolution
/// (Android TV rend souvent en 960×540 dp).
class ScaledCanvas extends StatelessWidget {
  const ScaledCanvas({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: Colors.black,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: Design.width,
          height: Design.height,
          child: MediaQuery(
            data: mq.copyWith(
              size: const Size(Design.width, Design.height),
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
              textScaler: TextScaler.noScaling,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Fond dégradé vert sombre commun à tous les écrans.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF070B09), AppColors.bgTop, Color(0xFF15241D)],
          stops: [0, .55, 1],
        ),
      ),
      child: child ?? const SizedBox.expand(),
    );
  }
}

/// Image réseau avec placeholder et repli silencieux.
/// Affiche affichée en entier (quel que soit son format) sur un fond flouté
/// de la même image, pour ne jamais rogner le texte d'un visuel promo.
class PosterImage extends StatelessWidget {
  const PosterImage(this.url, {super.key});
  final String? url;

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) return NetImage(url);
    return Stack(fit: StackFit.expand, children: [
      ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.decal),
        child: Opacity(opacity: .55, child: NetImage(url)),
      ),
      NetImage(url, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
    ]);
  }
}

class NetImage extends StatelessWidget {
  const NetImage(this.url,
      {super.key, this.fit = BoxFit.cover, this.alignment = Alignment.center, this.placeholder, this.asset});
  final String? url;

  /// Image embarquée prioritaire (logos) ; si elle manque, on charge [url].
  final String? asset;
  final BoxFit fit;
  final Alignment alignment;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final ph = placeholder ??
        const ColoredBox(
          color: Color(0xFF1B2A22),
          child: Center(child: Icon(Icons.tv_rounded, color: Color(0x33FFFFFF), size: 48)),
        );
    if (asset != null) {
      return Image.asset(
        asset!,
        fit: fit,
        alignment: alignment,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => NetImage(url, fit: fit, alignment: alignment, placeholder: placeholder),
      );
    }
    if (url == null || url!.isEmpty) return ph;
    return Image.network(
      url!,
      fit: fit,
      alignment: alignment,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => ph,
      frameBuilder: (_, child, frame, sync) => sync || frame != null
          ? child
          : Stack(fit: StackFit.passthrough, children: [ph, Opacity(opacity: 0, child: child)]),
    );
  }
}

/// Barre de progression fine (programme en cours).
class ThinProgress extends StatelessWidget {
  const ThinProgress(this.value, {super.key, this.height = 4});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(children: [
          const Positioned.fill(child: ColoredBox(color: AppColors.progressTrack)),
          FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            child: const ColoredBox(color: Colors.white),
          ),
        ]),
      ),
    );
  }
}

/// Badge « • EN DIRECT ».
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.large = true});
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 32 : 12, vertical: large ? 10 : 4),
      decoration: BoxDecoration(border: Border.all(color: const Color(0x66FFFFFF), width: 1.5)),
      child: Text(
        '•EN DIRECT',
        style: TextStyle(
          color: AppColors.accent,
          fontWeight: FontWeight.w400,
          fontSize: large ? 24 : 16,
        ),
      ),
    );
  }
}

/// Titre de section + sous-titre optionnel.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: AppText.sectionTitle),
        if (subtitle != null) ...[
          const SizedBox(height: 10),
          Text(subtitle!, style: AppText.sectionSubtitle),
        ],
      ]),
    );
  }
}

/// Rangée horizontale défilante d'éléments focusables.
///
/// - ← / → déplacent le focus d'un élément à l'autre dans la rangée ; aux extrémités
///   le focus reste en place (pas de saut vers une autre rangée).
/// - En revenant sur la rangée (↑ / ↓), le focus retrouve le dernier élément visité
///   et la rangée garde sa position de défilement.
class HRow extends StatefulWidget {
  const HRow({
    super.key,
    required this.children,
    required this.height,
    this.spacing = 30,
    this.padding,
    this.trapLeftEdge = true,
    this.preferred,
    this.alignStart = true,
    this.perScreen,
  });
  final List<Widget> children;
  final double height;

  /// Nombre de cartes visibles à l'écran : les cartes qui lisent [RowCardWidth]
  /// prennent la largeur qui en fait tenir exactement autant (null : largeur propre).
  final int? perScreen;

  /// true (cartes) : l'élément hors écran se cale sur la marge gauche.
  /// false (filtres, jours) : défilement minimal.
  final bool alignStart;
  final double spacing;
  final EdgeInsets? padding;

  /// false : ← sur le premier élément laisse le focus sortir à gauche (ex. Guide TV).
  final bool trapLeftEdge;

  /// Élément qui reçoit le focus quand on entre dans la rangée (sinon le dernier visité).
  final FocusNode? preferred;

  @override
  State<HRow> createState() => _HRowState();
}

class _HRowState extends State<HRow> {
  @override
  Widget build(BuildContext context) {
    final padding = widget.padding ?? const EdgeInsets.symmetric(horizontal: Design.gutter);
    return RowFocusTrap(
      trapLeft: widget.trapLeftEdge,
      preferred: widget.preferred,
      child: SizedBox(
        height: widget.height,
        // Les cartes qui défilent vers la gauche disparaissent à la marge (pas de débordement) ;
        // en haut, en bas et à droite, le focus agrandi et la carte suivante restent visibles.
        child: ClipRect(
          clipper: _LeadingEdgeClipper(padding.left - 14),
          child: RowRevealStart(
            leading: padding.left,
            enabled: widget.alignStart,
            // Marge de fin élargie : la dernière carte peut elle aussi se caler à gauche,
            // sans laisser de carte coupée à la marge.
            child: LayoutBuilder(
              builder: (context, box) => RowCardWidth(
                width: widget.alignStart && widget.perScreen != null
                    // 4 cartes de la marge gauche jusqu'au bord droit (12 px pour le cadre de focus).
                    ? ((box.maxWidth - padding.left - 12 - (widget.perScreen! - 1) * widget.spacing) /
                            widget.perScreen!)
                        .floorToDouble()
                    : null,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: widget.alignStart
                      ? padding.copyWith(right: math.max(padding.right, box.maxWidth - padding.left - 140))
                      : padding,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < widget.children.length; i++) ...[
                        if (i > 0) SizedBox(width: widget.spacing),
                        widget.children[i],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Largeur des cartes d'une rangée [HRow] (4 par écran).
class RowCardWidth extends InheritedWidget {
  const RowCardWidth({super.key, required this.width, required super.child});
  final double? width;

  static double? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<RowCardWidth>()?.width;

  @override
  bool updateShouldNotify(RowCardWidth old) => old.width != width;
}

class _LeadingEdgeClipper extends CustomClipper<Rect> {
  _LeadingEdgeClipper(this.left);
  final double left;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(math.max(0, left), -400, size.width + 400, size.height + 400);

  @override
  bool shouldReclip(_LeadingEdgeClipper old) => old.left != left;
}

/// Page défilante section par section : une marge de fin suffisante permet à chaque
/// section (y compris les dernières) de venir se caler en haut de l'écran.
class SectionScroll extends StatelessWidget {
  const SectionScroll(
      {super.key, required this.child, this.padding = EdgeInsets.zero, this.controller, this.lastMin = 320});
  final Widget child;
  final EdgeInsets padding;
  final ScrollController? controller;

  /// Hauteur minimale supposée de la dernière section.
  final double lastMin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          controller: controller,
          padding: padding.copyWith(bottom: math.max(padding.bottom, box.maxHeight - lastMin)),
          child: child,
        ),
      );
}

/// FutureBuilder avec états chargement / erreur / vide homogènes.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({
    super.key,
    required this.load,
    required this.builder,
    this.loading,
    this.isEmpty,
    this.empty,
    this.compact = false,
  });

  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;
  final Widget? loading;
  final bool Function(T)? isEmpty;
  final Widget? empty;

  /// En mode compact (rangée de l'accueil), les erreurs et les vides sont masqués.
  final bool compact;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  late Future<T> _future = widget.load();

  void _retry() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          // Squelette (formes grises animées) à la place du contenu.
          return widget.loading ??
              (widget.compact
                  ? const SkeletonRow()
                  : const Padding(
                      padding: EdgeInsets.fromLTRB(96, 20, 96, 0),
                      child: SkeletonGrid(),
                    ));
        }
        if (snap.hasError) {
          if (widget.compact) return const SizedBox.shrink();
          final e = snap.error;
          return ErrorPanel(
            message: e is TveException ? e.userMessage : 'Impossible de charger le contenu.\nVérifiez votre connexion.',
            onRetry: _retry,
          );
        }
        final data = snap.data as T;
        if (widget.isEmpty?.call(data) ?? false) {
          return widget.compact
              ? const SizedBox.shrink()
              : (widget.empty ?? const EmptyPanel('Aucun contenu pour le moment.'));
        }
        return widget.builder(context, data);
      },
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(60),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wifi_off_rounded, size: 72, color: AppColors.textMuted),
          const SizedBox(height: 20),
          Text(message, textAlign: TextAlign.center, style: AppText.sectionSubtitle),
          if (onRetry != null) ...[
            const SizedBox(height: 30),
            PillButton(label: 'RÉESSAYER', icon: Icons.refresh_rounded, onSelect: onRetry, autofocus: true),
          ],
        ]),
      ),
    );
  }
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel(this.message, {super.key, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(80),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 72, color: AppColors.textMuted),
          const SizedBox(height: 20),
          Text(message, textAlign: TextAlign.center, style: AppText.sectionSubtitle),
        ]),
      ),
    );
  }
}

/// Bouton rectangulaire des maquettes (« REGARDER EN DIRECT »).
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    this.icon,
    this.onSelect,
    this.autofocus = false,
    this.focusNode,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onSelect;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return _Btn(label: label, icon: icon, onSelect: onSelect, autofocus: autofocus, focusNode: focusNode);
  }
}

class _Btn extends StatelessWidget {
  const _Btn({required this.label, this.icon, this.onSelect, this.autofocus = false, this.focusNode});
  final String label;
  final IconData? icon;
  final VoidCallback? onSelect;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      outline: true,
      autofocus: autofocus,
      focusNode: focusNode,
      onSelect: onSelect,
      builder: (context, f) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 30),
        decoration: BoxDecoration(
          color: f ? const Color(0xFF0A120E) : const Color(0x26FFFFFF),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 40, color: f ? AppColors.text : AppColors.text),
            const SizedBox(width: 18),
          ],
          Text(label,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w400,
                color: AppColors.text,
              )),
        ]),
      ),
    );
  }
}
