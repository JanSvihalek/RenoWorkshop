import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';
import '../../domain/entities/service_order.dart';
import '../novy_detail/animace_osy.dart' show PulzBodu;
import 'order_status_visuals.dart';

/// Štítek dílenského stavu (Jan 8. 12. 2026): probíhající plný s pulzující
/// tečkou, dokončený (další nezahájen) světlý, obtažený, s fajfkou; bez
/// stavu šedý. V plánovači a v tabulce zakázek, stejně jako na webu
/// (`StavZnacka`).
class StitekStavu extends StatelessWidget {
  const StitekStavu({
    super.key,
    required this.zakazka,
    this.barva,
    this.fontSize = 11.5,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
  });

  final ServiceOrder zakazka;

  /// Výplň probíhajícího stavu; bez ní barva stavu.
  final Color? barva;
  final double fontSize;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final stav = zakazka.stav;
    final dokonceno =
        stav != null && zakazka.historieStavu.firstOrNull?.dokonceno != null;
    final styl = AppTextStyles.badge.copyWith(fontSize: fontSize);

    if (stav == null) {
      return Container(
        key: const Key('stitek-stavu-bez'),
        padding: padding,
        decoration: BoxDecoration(
          color: palette.hairline,
          borderRadius: BorderRadius.circular(Radii.badge),
        ),
        child: Text(
          'Bez stavu',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: styl.copyWith(color: palette.muted),
        ),
      );
    }
    if (dokonceno) {
      return Tooltip(
        message: '${stav.nazev} - dokončeno, další nezahájen',
        child: Container(
          key: const Key('stitek-stavu-dokonceny'),
          padding: padding.copyWith(
            left: padding.left - 1,
            right: padding.right - 1,
            top: padding.top - 1,
            bottom: padding.bottom - 1,
          ),
          decoration: BoxDecoration(
            color: palette.card,
            border: Border.all(color: palette.hairline2),
            borderRadius: BorderRadius.circular(Radii.badge),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_rounded,
                size: fontSize + 2,
                color: AppColors.readyGreen,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  stav.nazev,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: styl.copyWith(color: palette.muted),
                ),
              ),
            ],
          ),
        ),
      );
    }
    const svetleModra = Color(0xFF8FC1FF);
    return Container(
      key: const Key('stitek-stavu-probiha'),
      padding: padding,
      decoration: BoxDecoration(
        color: barva ?? stav.barva(context),
        borderRadius: BorderRadius.circular(Radii.badge),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PulzBodu(
            barva: svetleModra,
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: svetleModra,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              stav.nazev,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: styl.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
