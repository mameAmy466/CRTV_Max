import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Affiche la vidéo seulement quand de vraies images arrivent.
///
/// Sur Android TV, la surface vidéo existe dès l'initialisation du lecteur mais reste
/// vide (tampon YUV à zéro = écran VERT) jusqu'à la première image décodée, ce qui
/// peut prendre plusieurs secondes sur un direct HLS. On garde donc [placeholder]
/// (visuel de la chaîne, noir…) tant que la lecture n'a pas réellement avancé, puis la
/// vidéo apparaît en fondu.
class FirstFrame extends StatefulWidget {
  const FirstFrame({
    super.key,
    required this.controller,
    required this.child,
    this.placeholder,
    this.onShown,
    this.initiallyShown = false,
  });

  /// Lecteur repris déjà en lecture (aperçu ⇄ plein écran) : vidéo affichée aussitôt.
  final bool initiallyShown;
  final VoidCallback? onShown;
  final VideoPlayerController controller;
  final Widget child;
  final Widget? placeholder;

  @override
  State<FirstFrame> createState() => _FirstFrameState();
}

class _FirstFrameState extends State<FirstFrame> {
  bool _shown = false;
  Duration? _start;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_check);
    _initial();
  }

  void _initial() {
    if (widget.initiallyShown && widget.controller.value.isInitialized) {
      _shown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onShown?.call();
      });
    } else {
      _check();
    }
  }

  @override
  void didUpdateWidget(FirstFrame old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_check);
      _t?.cancel();
      _shown = false;
      _start = null;
      widget.controller.addListener(_check);
      _initial();
    }
  }

  void _check() {
    if (_shown || _t != null) return;
    final v = widget.controller.value;
    if (!v.isInitialized) return;
    _start ??= v.position;
    // La position avance et le lecteur ne charge plus : des images sont affichées.
    if (v.isPlaying && !v.isBuffering && v.position > _start! + const Duration(milliseconds: 400)) {
      _t = Timer(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        setState(() => _shown = true);
        widget.onShown?.call();
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    widget.controller.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        // La vidéo est toujours construite et jamais rendue transparente : sur Android,
        // une surface native (platformView) ignore l'opacité Flutter et apparaissait
        // en petit carré / en vert par-dessus l'écran de chargement. On la masque donc
        // en posant l'écran de chargement (opaque) PAR-DESSUS, qui s'efface ensuite.
        widget.child,
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: _shown ? 0 : 1,
            duration: const Duration(milliseconds: 250),
            child: widget.placeholder ?? const ColoredBox(color: Colors.black),
          ),
        ),
      ]);
}
