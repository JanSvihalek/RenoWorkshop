import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/dimens.dart';
import '../../../core/utils/date_formats.dart';

/// „12. 10. – 14. 10. 2026", přes rok s rokem u obou.
String obdobiPlanu(DateTime od, DateTime do_) {
  final zacatek = od.year == do_.year
      ? AppDateFormat.dayMonth(od)
      : AppDateFormat.date(od);
  return '$zacatek – ${AppDateFormat.date(do_)}';
}

/// „3. 11." jeden den, „4.–5. 11." v měsíci, jinak „30. 10. – 2. 11.".
String kratkeObdobiPlanu(DateTime od, DateTime do_) {
  if (od.year == do_.year && od.month == do_.month) {
    return od.day == do_.day
        ? AppDateFormat.dayMonth(od)
        : '${od.day}.–${AppDateFormat.dayMonth(do_)}';
  }
  return '${AppDateFormat.dayMonth(od)} – ${AppDateFormat.dayMonth(do_)}';
}

/// „1 den", „3 dny", „5 dní".
String pocetDni(int n) =>
    '$n ${n == 1
        ? 'den'
        : n >= 2 && n <= 4
        ? 'dny'
        : 'dní'}';

/// „KÓD 416" - kód laku jako štítek.
/// Štítek NEZAHÁJEN - úkon plánu měl začít a nezačal ([jeNezahajeny]).
/// Na pruhu v plánovači i v průběhu opravy v detailu, jako na webu.
class StitekNezahajen extends StatelessWidget {
  const StitekNezahajen({
    super.key,
    this.naPruhu = false,
    this.text = 'NEZAHÁJEN',
  });

  /// Na pruhu menší.
  final bool naPruhu;

  /// Stejným štítkem v plánovači i „PŘES PLÁN“.
  final String text;

  /// Oranžová jako na webu (`--oranzova`, `--oranzova-text`).
  static const _oranzova = Color(0xFFE8A93A);

  @override
  Widget build(BuildContext context) {
    final barvaTextu = context.isDarkMode ? _oranzova : const Color(0xFFB8740A);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: naPruhu ? 5 : 6, vertical: 1),
      decoration: BoxDecoration(
        color: _oranzova.withValues(alpha: 0.14),
        border: Border.all(color: _oranzova),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: AppTextStyles.monoLabel.copyWith(
          fontSize: naPruhu ? 9 : 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: barvaTextu,
        ),
      ),
    );
  }
}

class KodLaku extends StatelessWidget {
  const KodLaku({
    super.key,
    required this.kod,
    this.naPruhu = false,
    this.kratky = false,
  });

  final String kod;

  /// Na barevném pruhu v plánu - bílý podklad.
  final bool naPruhu;

  /// Telefon: jen kód bez „KÓD“, šedý štítek, mono 11.
  final bool kratky;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (kratky) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: context.isDarkMode
              ? palette.background
              : const Color(0xFFEEF0F3),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          kod,
          maxLines: 1,
          style: TextStyle(
            fontFamily: AppFonts.mono,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: palette.text,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.sm, vertical: 2),
      decoration: BoxDecoration(
        color: naPruhu ? Colors.white : palette.background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'KÓD ',
              style: AppTextStyles.overline.copyWith(
                fontSize: 9.5,
                color: naPruhu ? const Color(0xFF4A5568) : palette.muted,
              ),
            ),
            TextSpan(
              text: kod,
              style: AppTextStyles.metaSmall.copyWith(
                fontWeight: FontWeight.w700,
                color: naPruhu ? const Color(0xFF1A2233) : palette.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
