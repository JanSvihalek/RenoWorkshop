import 'package:flutter/material.dart';

/// Znak aplikace - kresba stejná jako na webu.
enum ZnakAplikace {
  /// `web/public/ikona.svg` - klíč RenoWorkshopu.
  zakazky,

  /// `web/public/ikona-plan.svg` - kalendář.
  plan,

  /// `web/public/ikona-admin.svg` - štít s postavou.
  admin,
}

/// Ikona aplikace RenoWorkshopu: navy dlaždice s bílým znakem a modrým
/// bodem, stejná v přepínači aplikací i jako logo svislého pruhu.
///
/// Kreslí se podle SVG z webu ve stejných souřadnicích (100 × 100), takže
/// je ostrá v každé velikosti. Změna ikony na webu patří i sem.
class IkonaAplikace extends StatelessWidget {
  const IkonaAplikace(
    this.znak, {
    super.key,
    this.velikost = 44,
    this.zaobleni = 12,
  });

  final ZnakAplikace znak;

  /// Logo pruhu 44 px, v přepínači 40 - jako na webu.
  final double velikost;
  final double zaobleni;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(zaobleni),
    child: CustomPaint(
      size: Size.square(velikost),
      painter: _KresbaIkony(znak),
    ),
  );
}

class _KresbaIkony extends CustomPainter {
  const _KresbaIkony(this.znak);

  final ZnakAplikace znak;

  // Barvy ikony - stejné ve světlém i tmavém režimu.
  static final _navy = Paint()..color = const Color(0xFF031E49);
  static final _bila = Paint()..color = const Color(0xFFFFFDFE);
  static final _modra = Paint()..color = const Color(0xFF4599FE);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), _navy);
    switch (znak) {
      case ZnakAplikace.zakazky:
        _klic(canvas);
      case ZnakAplikace.plan:
        _kalendar(canvas);
      case ZnakAplikace.admin:
        _stit(canvas);
    }
    canvas
      ..drawCircle(const Offset(78, 78), 10, _navy)
      ..drawCircle(const Offset(78, 78), 7, _modra);
  }

  void _obdelnik(
    Canvas canvas,
    double x,
    double y,
    double sirka,
    double vyska,
    double zaobleni,
    Paint barva,
  ) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, sirka, vyska),
      Radius.circular(zaobleni),
    ),
    barva,
  );

  void _klic(Canvas canvas) {
    canvas
      ..save()
      ..translate(50, 50)
      ..rotate(-0.7853981633974483) // -45°
      ..translate(-50, -50);
    _obdelnik(canvas, 43, 26, 14, 48, 7, _bila);
    // Dvě stejné hlavy klíče, každá otevřená ven.
    for (final (stred, vyrez) in const [(25.0, 4.0), (75.0, 75.0)]) {
      canvas
        ..drawCircle(Offset(50, stred), 15, _bila)
        ..drawCircle(Offset(50, stred), 7, _navy)
        ..drawRect(Rect.fromLTWH(43, vyrez, 14, 21), _navy);
    }
    canvas.restore();
  }

  void _kalendar(Canvas canvas) {
    _obdelnik(canvas, 18, 22, 64, 58, 9, _bila);
    canvas.drawRect(const Rect.fromLTWH(18, 34, 64, 5), _navy);
    _obdelnik(canvas, 31, 13, 8, 18, 4, _bila);
    _obdelnik(canvas, 61, 13, 8, 18, 4, _bila);
    _obdelnik(canvas, 28, 47, 11, 9, 2, _navy);
    _obdelnik(canvas, 44.5, 47, 11, 9, 2, _navy);
    _obdelnik(canvas, 61, 47, 11, 9, 2, _modra);
    _obdelnik(canvas, 28, 62, 11, 9, 2, _navy);
    _obdelnik(canvas, 44.5, 62, 11, 9, 2, _navy);
  }

  void _stit(Canvas canvas) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(50, 14)
          ..lineTo(80, 27)
          ..lineTo(80, 47)
          ..cubicTo(80, 66, 67, 81, 50, 87)
          ..cubicTo(33, 81, 20, 66, 20, 47)
          ..lineTo(20, 27)
          ..close(),
        _bila,
      )
      ..drawCircle(const Offset(50, 42), 9, _navy)
      ..drawPath(
        Path()
          ..moveTo(33, 66)
          ..cubicTo(33, 56, 41, 54, 50, 54)
          ..cubicTo(59, 54, 67, 56, 67, 66)
          ..close(),
        _navy,
      );
  }

  @override
  bool shouldRepaint(_KresbaIkony old) => old.znak != znak;
}
