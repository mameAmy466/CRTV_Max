import 'package:flutter/material.dart';

import '../../services/app_data.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

/// Écran de démarrage : logo CRTV + liseré tricolore, réseaux sociaux, site web.
/// Charge le groupe et les chaînes pendant l'animation.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait([
      AppData.bootstrap().then((_) {
        if (mounted) setState(() {});
      }),
      Future.delayed(const Duration(milliseconds: 2200)),
    ]);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, __, ___) => const Shell(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _anim, curve: const Interval(0, .6, curve: Curves.easeOut));
    final bar = CurvedAnimation(parent: _anim, curve: const Interval(.35, 1, curve: Curves.easeOutCubic));
    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        const _SplashBackground(),
        Center(
          child: FadeTransition(
            opacity: fade,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 330,
                height: 125,
                child: Image.asset(
                  'assets/images/crtv_logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => NetImage(
                    AppData.logo,
                    fit: BoxFit.contain,
                    placeholder: const SizedBox.shrink(),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              AnimatedBuilder(
                animation: bar,
                builder: (_, __) => SizedBox(
                  width: 325 * bar.value,
                  height: 5,
                  child: const Row(children: [
                    Expanded(flex: 100, child: ColoredBox(color: Color(0xFF1E9E3E))),
                    SizedBox(width: 3),
                    Expanded(flex: 110, child: ColoredBox(color: Color(0xFFE2302B))),
                    SizedBox(width: 3),
                    Expanded(flex: 110, child: ColoredBox(color: Color(0xFFFFD500))),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        Positioned(
          left: 120,
          bottom: 82,
          child: FadeTransition(
            opacity: fade,
            child: const Row(children: [
              _Social('f', serif: true),
              SizedBox(width: 26),
              _Social('𝕏'),
              SizedBox(width: 26),
              Icon(Icons.camera_alt_outlined, size: 20, color: AppColors.text),
              SizedBox(width: 26),
              _Social('in', bold: true),
            ]),
          ),
        ),
        Positioned(
          right: 106,
          bottom: 70,
          child: FadeTransition(
            opacity: fade,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF15281F),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.near_me_outlined, size: 22, color: AppColors.text),
                SizedBox(width: 14),
                Text('www.crtv.cm', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                SizedBox(width: 14),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Social extends StatelessWidget {
  const _Social(this.glyph, {this.serif = false, this.bold = false});
  final String glyph;
  final bool serif;
  final bool bold;

  @override
  Widget build(BuildContext context) => Text(
        glyph,
        style: TextStyle(
          fontSize: 19,
          color: AppColors.text,
          fontWeight: bold ? FontWeight.w400 : FontWeight.w400,
          fontFamily: serif ? 'serif' : null,
        ),
      );
}

/// Dégradé sombre avec de grands arcs discrets, comme sur la maquette.
class _SplashBackground extends StatelessWidget {
  const _SplashBackground();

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
        child: CustomPaint(painter: _ArcsPainter(), size: Size.infinite),
      );
}

class _ArcsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 160
      ..color = const Color(0x04FFFFFF);
    canvas.drawCircle(Offset(size.width * .42, size.height * 1.05), size.height * .85, p);
    canvas.drawCircle(Offset(size.width * .78, size.height * .95), size.height * .7, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
