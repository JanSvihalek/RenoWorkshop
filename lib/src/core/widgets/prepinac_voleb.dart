import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import '../theme/dimens.dart';

/// Přepínač z několika voleb - vybraná je „vystouplá" z podkladu. Velké
/// terče se v rukavicích trefují líp než položky rozbalovacího seznamu.
class PrepinacVoleb<T> extends StatelessWidget {
  const PrepinacVoleb({
    super.key,
    required this.hodnoty,
    required this.vybrana,
    required this.popisek,
    required this.onZmena,
    this.ikona,
    this.vyska = 38,
  });

  final List<T> hodnoty;
  final T vybrana;
  final String Function(T hodnota) popisek;
  final ValueChanged<T> onZmena;

  /// Ikona před popiskem - v nabídce účtu, v Nastavení bez ní.
  final IconData Function(T hodnota)? ikona;
  final double vyska;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    Widget obsah(T hodnota) {
      final barva = hodnota == vybrana
          ? palette.text
          : ikona == null
          ? palette.muted
          : palette.muted2;
      final text = Text(
        popisek(hodnota),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.cardBody.copyWith(
          color: barva,
          fontWeight: hodnota == vybrana ? FontWeight.w600 : FontWeight.w400,
        ),
      );
      final obrazek = ikona?.call(hodnota);
      if (obrazek == null) return text;
      // Velké písmo telefonu se zmenší, ať se popisek neuřízne.
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Insets.xxs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(obrazek, size: 18, color: barva),
              const SizedBox(width: Insets.xs),
              text,
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(Radii.button),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        children: [
          for (final hodnota in hodnoty)
            Expanded(
              child: Semantics(
                button: true,
                selected: hodnota == vybrana,
                inMutuallyExclusiveGroup: true,
                child: GestureDetector(
                  onTap: () => onZmena(hodnota),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: vyska,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hodnota == vybrana
                          ? palette.card
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(Radii.button - 3),
                      border: hodnota == vybrana
                          ? Border.all(color: palette.hairline2)
                          : null,
                      boxShadow: hodnota == vybrana ? palette.cardShadow : null,
                    ),
                    child: obsah(hodnota),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
