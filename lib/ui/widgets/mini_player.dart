import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/radio_player.dart';
import '../theme.dart';
import 'common.dart';
import 'focusable.dart';

/// Mini-lecteur radio affiché en bas de l'écran dans toute l'application :
/// la radio continue pendant la navigation.
///
/// ↓ depuis le bas d'un écran pour l'atteindre, ←/→ entre Lecture et Fermer,
/// ↑ pour revenir au contenu. La touche Lecture/Pause de la télécommande le contrôle partout.
class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key, required this.onLeaveUp, this.onOpen});

  /// ↑ depuis la barre : retour au dernier élément du contenu.
  final VoidCallback onLeaveUp;

  /// OK sur la zone titre : ouvre l'onglet Audios.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = RadioPlayer.instance;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final t = p.track;
        if (t == null) return const SizedBox.shrink();
        final status = p.error ??
            (p.loading
                ? 'Connexion…'
                : p.playing
                    ? (t.live ? 'En direct' : 'En lecture')
                    : 'En pause');
        return Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, e) {
            if (e is KeyUpEvent) return KeyEventResult.ignored;
            if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
              onLeaveUp();
              return KeyEventResult.handled;
            }
            if (e.logicalKey == LogicalKeyboardKey.arrowDown) return KeyEventResult.handled;
            return KeyEventResult.ignored;
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                width: 700,
                height: 76,
                padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                decoration: BoxDecoration(
                  color: const Color(0xCC0E1C15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: RowFocusTrap(
                  child: Row(children: [
                    // Logo de la station
                    Container(
                      width: 56,
                      height: 56,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B2A2A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: NetImage(t.logo ?? t.artwork,
                          asset: t.assetLogo, fit: BoxFit.contain, placeholder: const Icon(Icons.radio, size: 28)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TvFocusable(
                        reveal: false,
                        onSelect: onOpen,
                        builder: (_, f) => AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: f ? const Color(0x1FFFFFFF) : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(children: [
                                if (t.live && p.playing) ...[
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Flexible(
                                  child: Text(
                                    '${t.channelName.toUpperCase()} · $status',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: p.error != null ? AppColors.accent : AppColors.focus,
                                    ),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 2),
                              Text(t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 21, height: 1.15, color: AppColors.text)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Ouvrir le lecteur (plein écran pour un direct, page Audios pour un replay).
                    if (onOpen != null) ...[
                      _MiniButton(icon: Icons.open_in_full_rounded, onSelect: onOpen!),
                      const SizedBox(width: 10),
                    ],
                    _MiniButton(
                      icon: p.loading ? null : (p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      onSelect: p.toggle,
                    ),
                    const SizedBox(width: 10),
                    _MiniButton(icon: Icons.close_rounded, onSelect: p.stop),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.onSelect});

  /// null : chargement en cours.
  final IconData? icon;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => TvFocusable(
        reveal: false,
        onSelect: onSelect,
        builder: (_, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: f ? const Color(0xFF0A120E) : const Color(0x1AFFFFFF),
            border: Border.all(color: f ? AppColors.focus : Colors.transparent, width: 2),
          ),
          child: icon == null
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.focus),
                )
              : Icon(icon, size: 32, color: f ? AppColors.text : AppColors.text),
        ),
      );
}
