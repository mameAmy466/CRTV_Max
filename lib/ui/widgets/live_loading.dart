import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// Écran de chargement d'un lecteur (direct ou vidéo), affiché sur fond noir tant
/// que la première image n'est pas arrivée : logo de la chaîne, anneau de
/// chargement, « Chargement du direct… » et titre du programme.
class LiveLoading extends StatefulWidget {
  const LiveLoading({
    super.key,
    this.logo,
    this.assetLogo,
    this.label = 'Chargement du direct',
    this.title,
    this.compact = false,
    this.alignment = const Alignment(0, -.62),
  });

  final String? logo;
  final String? assetLogo;
  final String label;
  final String? title;

  /// Version réduite pour les aperçus en carte.
  final bool compact;
  final Alignment alignment;

  @override
  State<LiveLoading> createState() => _LiveLoadingState();
}

class _LiveLoadingState extends State<LiveLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _dots =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.compact ? .5 : 1.0;
    final hasLogo = widget.logo != null || widget.assetLogo != null;
    return ColoredBox(
      color: Colors.black,
      child: Align(
        alignment: widget.compact ? Alignment.center : widget.alignment,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 190 * k,
            height: 190 * k,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(
                child: CircularProgressIndicator(
                  strokeWidth: widget.compact ? 3 : 4,
                  color: AppColors.focus,
                  backgroundColor: const Color(0x1AFFFFFF),
                ),
              ),
              if (hasLogo)
                SizedBox(
                  width: 140 * k,
                  height: 80 * k,
                  child: NetImage(widget.logo,
                      asset: widget.assetLogo, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
                )
              else
                Icon(Icons.live_tv_rounded, size: 72 * k, color: AppColors.textMuted),
            ]),
          ),
          SizedBox(height: 34 * k),
          AnimatedBuilder(
            animation: _dots,
            builder: (_, __) {
              final n = (_dots.value * 4).floor() % 4;
              return Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 12 * k,
                  height: 12 * k,
                  decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                ),
                SizedBox(width: 14 * k),
                Text(widget.label.toUpperCase(),
                    style: TextStyle(fontSize: 26 * k, fontWeight: FontWeight.w500, letterSpacing: 1.5 * k)),
                SizedBox(
                  width: 40 * k,
                  child: Text('.' * n,
                      style: TextStyle(fontSize: 26 * k, fontWeight: FontWeight.w500, letterSpacing: 1.5 * k)),
                ),
              ]);
            },
          ),
          if (widget.title != null && widget.title!.isNotEmpty && !widget.compact) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: 1100,
              child: Text(widget.title!,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 30, color: AppColors.textDim)),
            ),
          ],
        ]),
      ),
    );
  }
}
