import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/app_data.dart';
import '../logos.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

/// Écran de démarrage animé (maquette « splash ») :
/// logo CRTV + liseré tricolore, réseaux sociaux en bas à gauche, www.crtv.cm à droite.
///
/// Pendant l'animation, toutes les données des écrans principaux sont préchargées
/// et enregistrées sur la TV ; le liseré tricolore sert de barre de progression.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  /// Entrée : logo, liseré, pieds de page.
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  /// Boucle lente : arcs de fond et reflet sur le logo.
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6))
    ..repeat();

  /// Sortie : léger zoom + fondu avant l'accueil.
  late final AnimationController _outro = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));

  double _progress = 0;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    // Le logo est décodé avant de lancer l'animation (pas d'apparition en deux temps).
    try {
      await precacheImage(const AssetImage(Logos.crtv), context).timeout(const Duration(seconds: 1));
    } catch (_) {}
    if (!mounted) return;
    _intro.forward();
    final minimum = Future.delayed(const Duration(milliseconds: 2400));
    // Préchargement des données (enregistrées sur la TV), plafonné à 15 s.
    await AppData.preload(onProgress: (p) {
      if (mounted) setState(() => _progress = p * .85);
    }).timeout(const Duration(seconds: 15), onTimeout: () {});
    if (mounted) setState(() {});
    // Préchargement des images principales (logos, visuels), plafonné à 4 s.
    await _warmImages().timeout(const Duration(seconds: 4), onTimeout: () {});
    if (mounted) setState(() => _progress = 1);
    await minimum;
    if (!mounted) return;
    setState(() => _leaving = true);
    await _outro.forward();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => const Shell(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  Future<void> _warmImages() async {
    final urls = AppData.imagesToWarm.take(24).toList();
    await Future.wait([
      for (final u in urls) precacheImage(NetworkImage(u), context, onError: (_, __) {}).catchError((_) {}),
    ]);
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    _outro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logoIn = CurvedAnimation(parent: _intro, curve: const Interval(0, .55, curve: Curves.easeOutCubic));
    final barIn = CurvedAnimation(parent: _intro, curve: const Interval(.3, .8, curve: Curves.easeOutCubic));
    final footIn = CurvedAnimation(parent: _intro, curve: const Interval(.5, 1, curve: Curves.easeOut));
    final out = CurvedAnimation(parent: _outro, curve: Curves.easeInCubic);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedBuilder(
        animation: Listenable.merge([_intro, _loop, _outro]),
        builder: (context, _) {
          final o = out.value;
          // Le fond reste en place ; seul le contenu s'efface avant l'accueil.
          return Stack(fit: StackFit.expand, children: [
            _SplashBackground(t: _loop.value),
            Opacity(
              opacity: 1 - o,
              child: Stack(fit: StackFit.expand, children: [
                // Logo + liseré
                Center(
                  child: Transform.scale(
                    scale: (.86 + .14 * logoIn.value) * (1 + .06 * o),
                    child: Opacity(
                      opacity: logoIn.value,
                      child: Transform.translate(
                        offset: Offset(0, 18 * (1 - logoIn.value)),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(
                            width: 325,
                            height: 120,
                            child: _ShineLogo(t: _intro.isCompleted ? _loop.value : -1),
                          ),
                          const SizedBox(height: 18),
                          _TricolorBar(
                            // Le liseré se dessine à l'entrée puis suit le chargement.
                            reveal: barIn.value,
                            progress: _leaving ? 1 : _progress,
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
                // Réseaux sociaux
                Positioned(
                  left: 120,
                  bottom: 80,
                  child: Opacity(
                    opacity: footIn.value,
                    child: Transform.translate(
                      offset: Offset(0, 14 * (1 - footIn.value)),
                      child: const Row(children: [
                        _Social('f'),
                        SizedBox(width: 28),
                        _Social('𝕏'),
                        SizedBox(width: 28),
                        Icon(Icons.camera_alt_outlined, size: 20, color: AppColors.text),
                        SizedBox(width: 28),
                        _Social('in'),
                      ]),
                    ),
                  ),
                ),
                // Site web
                Positioned(
                  right: 106,
                  bottom: 70,
                  child: Opacity(
                    opacity: footIn.value,
                    child: Transform.translate(
                      offset: Offset(0, 14 * (1 - footIn.value)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF15281F),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.near_me_outlined, size: 22, color: AppColors.text),
                          SizedBox(width: 14),
                          Text('www.crtv.cm', style: TextStyle(fontSize: 17)),
                          SizedBox(width: 14),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

/// Logo CRTV avec un reflet lumineux qui le traverse périodiquement.
class _ShineLogo extends StatelessWidget {
  const _ShineLogo({required this.t});

  /// Position du cycle 0..1 ; < 0 : pas de reflet.
  final double t;

  @override
  Widget build(BuildContext context) {
    final logo = NetImage(
      AppData.logo,
      asset: Logos.crtv,
      fit: BoxFit.contain,
      placeholder: const SizedBox.shrink(),
    );
    if (t < 0) return logo;
    // Le reflet passe pendant le premier tiers du cycle, puis pause.
    final x = (t / .35).clamp(0.0, 1.0) * 3 - 1.5;
    return Stack(fit: StackFit.expand, children: [
      logo,
      ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment(x - .5, -1),
          end: Alignment(x + .5, 1),
          colors: const [Color(0x00FFFFFF), Color(0x55FFFFFF), Color(0x00FFFFFF)],
          stops: const [.35, .5, .65],
        ).createShader(r),
        child: logo,
      ),
    ]);
  }
}

/// Liseré vert / rouge / jaune sous le logo, qui fait office de barre de progression.
class _TricolorBar extends StatelessWidget {
  const _TricolorBar({required this.reveal, required this.progress});
  final double reveal;
  final double progress;

  @override
  Widget build(BuildContext context) {
    const width = 325.0;
    final filled = width * reveal;
    return SizedBox(
      width: width,
      height: 5,
      child: Stack(alignment: Alignment.center, children: [
        // Piste discrète (étendue totale)
        Container(width: filled, height: 5, color: const Color(0x1AFFFFFF)),
        // Partie chargée, du centre vers les bords puis complète
        Align(
          alignment: Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            width: filled * (.25 + .75 * progress.clamp(0.0, 1.0)),
            height: 5,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: width,
                maxWidth: width,
                child: const Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 100, child: ColoredBox(color: Color(0xFF1E9E3E))),
                  SizedBox(width: 3),
                  Expanded(flex: 110, child: ColoredBox(color: Color(0xFFE2302B))),
                  SizedBox(width: 3),
                  Expanded(flex: 110, child: ColoredBox(color: Color(0xFFFFD500))),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Social extends StatelessWidget {
  const _Social(this.glyph);
  final String glyph;

  @override
  Widget build(BuildContext context) => Text(glyph, style: const TextStyle(fontSize: 19, color: AppColors.text));
}

/// Dégradé sombre avec de grands arcs discrets qui dérivent lentement.
class _SplashBackground extends StatelessWidget {
  const _SplashBackground({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF020504), Color(0xFF0B1713), Color(0xFF1A2C25)],
            stops: [0, .55, 1],
          ),
        ),
        child: CustomPaint(painter: _ArcsPainter(t), size: Size.infinite),
      );
}

class _ArcsPainter extends CustomPainter {
  _ArcsPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final a = t * 2 * math.pi;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 160
      ..color = const Color(0x05FFFFFF);
    canvas.drawCircle(
      Offset(size.width * (.42 + .015 * math.sin(a)), size.height * (1.05 + .02 * math.cos(a))),
      size.height * .85,
      p,
    );
    canvas.drawCircle(
      Offset(size.width * (.78 + .015 * math.cos(a)), size.height * (.95 + .02 * math.sin(a))),
      size.height * .7,
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _ArcsPainter old) => old.t != t;
}
