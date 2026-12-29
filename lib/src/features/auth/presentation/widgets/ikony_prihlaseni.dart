import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Klíč ze znaku aplikace (assets/icon/svg) kreslený přímo, ať jde mít
/// v libovolné velikosti. Ikony aplikace na ploše se to netýká.
Path _klic() {
  Path kruh(double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(0, y), radius: r));
  Path obdelnik(double y, double vyska) =>
      Path()..addRect(Rect.fromLTWH(-7, y, 14, vyska));

  var klic = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-7, -24, 14, 48),
        const Radius.circular(7),
      ),
    );
  for (final cast in [kruh(-25, 15), kruh(25, 15)]) {
    klic = Path.combine(PathOperation.union, klic, cast);
  }
  for (final otvor in [
    kruh(-25, 7),
    obdelnik(-46, 21),
    kruh(25, 7),
    obdelnik(25, 21),
  ]) {
    klic = Path.combine(PathOperation.difference, klic, otvor);
  }
  return klic.transform(Matrix4.rotationZ(-math.pi / 4).storage);
}

class _MalirKlice extends CustomPainter {
  const _MalirKlice({required this.barva, this.bod});

  final Color barva;

  /// Modrý bod vpravo dole; `null` = jen klíč.
  final Color? bod;

  /// Souřadnice jsou ze znaku 100 × 100 se středem v počátku.
  static final Path _cesta = _klic();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / 100)
      ..drawPath(_cesta, Paint()..color = barva);
    if (bod case final bod?) {
      canvas.drawCircle(const Offset(28, 28), 7, Paint()..color = bod);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MalirKlice old) => old.barva != barva || old.bod != bod;
}

/// Dlaždice se znakem aplikace.
class ZnakAplikace extends StatelessWidget {
  const ZnakAplikace({super.key, required this.velikost});

  final double velikost;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: velikost,
        height: velikost,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(velikost * 0.25),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: const CustomPaint(
          painter: _MalirKlice(
            barva: AppColors.surfaceWhite,
            bod: AppColors.accent,
          ),
        ),
      ),
    );
  }
}

/// Velký, sotva viditelný klíč v rohu tmavého panelu.
class ObrysKlice extends StatelessWidget {
  const ObrysKlice({super.key, required this.velikost});

  final double velikost;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(velikost),
      painter: const _MalirKlice(barva: AppColors.loginObrysKlice),
    ),
  );
}

/// Obličej v rámečku - Material takovou ikonu nemá.
class IkonaObliceje extends StatelessWidget {
  const IkonaObliceje({super.key, this.velikost = 24, required this.barva});

  final double velikost;
  final Color barva;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(velikost), painter: _MalirObliceje(barva));
}

class _MalirObliceje extends CustomPainter {
  const _MalirObliceje(this.barva);

  final Color barva;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final tah = Paint()
      ..color = barva
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    // Čtyři rohy rámečku - jeden otočený o čtvrt kruhu.
    final roh = Path()
      ..moveTo(-9, -4.5)
      ..lineTo(-9, -6)
      ..arcToPoint(const Offset(-6, -9), radius: const Radius.circular(3))
      ..lineTo(-4.5, -9);
    canvas.translate(12, 12);
    for (var i = 0; i < 4; i++) {
      canvas
        ..drawPath(roh, tah)
        ..rotate(math.pi / 2);
    }

    canvas
      ..drawLine(const Offset(-3.5, -3.5), const Offset(-3.5, -2), tah)
      ..drawLine(const Offset(3.5, -3.5), const Offset(3.5, -2), tah)
      ..drawPath(
        Path()
          ..moveTo(0.3, -3.5)
          ..lineTo(0.3, 0.6)
          ..lineTo(-0.8, 0.6),
        tah,
      )
      ..drawPath(
        Path()
          ..moveTo(-3.2, 3.4)
          ..quadraticBezierTo(0, 6, 3.2, 3.4),
        tah,
      );
  }

  @override
  bool shouldRepaint(_MalirObliceje old) => old.barva != barva;
}
