import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/dimens.dart';

enum DruhTlacitka { hlavni, vedlejsi, nebezpecne }

/// Tlačítko obrazovky focení: modré, s okrajem, nebo jen červený text.
/// Výška aspoň 48 bodů, delší popisek (velké písmo) se zalomí.
class TlacitkoFoceni extends StatelessWidget {
  const TlacitkoFoceni({
    super.key,
    required this.popis,
    required this.onPressed,
    this.druh = DruhTlacitka.hlavni,
    this.ikona,
  });

  final String popis;
  final VoidCallback? onPressed;
  final DruhTlacitka druh;
  final IconData? ikona;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ikona != null) ...[
          Icon(ikona, size: 20),
          const SizedBox(width: Insets.sm),
        ],
        Flexible(child: Text(popis, textAlign: TextAlign.center)),
      ],
    );
    final tvar = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.button),
    );
    const vyska = Size(48, 48);
    return switch (druh) {
      DruhTlacitka.hlavni => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.repairBlue,
          foregroundColor: Colors.white,
          minimumSize: vyska,
          shape: tvar,
        ),
        child: text,
      ),
      DruhTlacitka.vedlejsi => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.text,
          backgroundColor: palette.card,
          textStyle: AppTextStyles.buttonLabel,
          side: BorderSide(color: palette.hairline2),
          minimumSize: vyska,
          shape: tvar,
        ),
        child: text,
      ),
      DruhTlacitka.nebezpecne => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.odhlasit(context),
          textStyle: AppTextStyles.buttonLabel,
          minimumSize: vyska,
          shape: tvar,
        ),
        child: text,
      ),
    };
  }
}

/// Jedna volba v [zobrazOkno].
class VolbaOkna<T> {
  const VolbaOkna(this.popis, this.hodnota, [this.druh = DruhTlacitka.hlavni]);

  final String popis;
  final T hodnota;
  final DruhTlacitka druh;
}

/// Otázka při focení: na telefonu zespodu, na tabletu uprostřed.
/// Klepnutí mimo okno ho jen zavře (`null`).
Future<T?> zobrazOkno<T>(
  BuildContext context, {
  required bool naTabletu,
  required String nadpis,
  required WidgetBuilder text,
  required List<VolbaOkna<T>> volby,
}) {
  Widget obsah(BuildContext okno) => SingleChildScrollView(
    padding: const EdgeInsets.all(Insets.xxl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            nadpis,
            style: AppTextStyles.appBarTitle(
              isIOS: false,
            ).copyWith(fontSize: 18, color: okno.palette.text),
          ),
        ),
        const SizedBox(height: Insets.sm),
        DefaultTextStyle.merge(
          style: AppTextStyles.noteText.copyWith(color: okno.palette.muted2),
          child: Builder(builder: text),
        ),
        const SizedBox(height: Insets.xl),
        for (final (i, volba) in volby.indexed) ...[
          if (i > 0) const SizedBox(height: Insets.sm),
          TlacitkoFoceni(
            popis: volba.popis,
            druh: volba.druh,
            onPressed: () => Navigator.of(okno).pop(volba.hodnota),
          ),
        ],
      ],
    ),
  );

  if (naTabletu) {
    return showDialog<T>(
      context: context,
      builder: (okno) => Dialog(
        backgroundColor: okno.palette.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: obsah(okno),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (okno) => SafeArea(top: false, child: obsah(okno)),
  );
}
