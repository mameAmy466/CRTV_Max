import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// Écran de chargement d'un lecteur (direct ou vidéo), affiché sur fond noir tant
/// que la première image n'est pas arrivée : uniquement l'anneau de chargement
/// autour du logo de la chaîne (ni texte, ni contrôles).
class LiveLoading extends StatefulWidget {
  const LiveLoading({
    super.key,
    this.logo,
    this.assetLogo,
    this.label = 'Chargement du direct',
    this.title,
    this.compact = false,
    this.alignment = Alignment.center,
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

class _LiveLoadingState extends State<LiveLoading> {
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
        ]),
      ),
    );
  }
}
