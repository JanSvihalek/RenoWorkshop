import 'package:flutter/material.dart';

import '../../features/orders/domain/repositories/service_order_repository.dart';
import '../chyby/zobrazeni_chyby.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import '../theme/dimens.dart';

/// Formátovaná hláška ze služby, když ji chyba nese (`error.display`).
ZobrazeniChyby? zobrazeniChyby(Object? chyba) =>
    chyba is ServiceOrderException ? chyba.zobrazeni : null;

/// Barva tónu z palety aplikace - červená jako po termínu, oranžová jako
/// blížící se termín, modrá jako akcent.
Color barvaTonu(BuildContext context, TonChyby ton) => switch (ton) {
  TonChyby.danger => AppColors.danger,
  TonChyby.warning =>
    context.isDarkMode ? const Color(0xFFE8A93A) : const Color(0xFFC27A00),
  TonChyby.info => AppColors.accent,
};

/// Ikona ze jména ve službě; neznámé jméno podle tónu.
IconData ikonaHlasky(ZobrazeniChyby z) => switch (z.ikona) {
  'update' => Icons.system_update_alt_rounded,
  'warning' => Icons.warning_amber_rounded,
  'error' => Icons.error_outline_rounded,
  'info' => Icons.info_outline_rounded,
  'lock' => Icons.lock_outline_rounded,
  _ => switch (z.ton) {
    TonChyby.danger => Icons.error_outline_rounded,
    TonChyby.warning => Icons.warning_amber_rounded,
    TonChyby.info => Icons.info_outline_rounded,
  },
};

/// Text hlášky s tučnými částmi (`**takhle**`).
class TextHlasky extends StatelessWidget {
  const TextHlasky(this.text, {super.key, this.zdedit = false});

  final String text;

  /// Písmo okolí (obsah okna) místo písma karty - okno si ho nastavuje
  /// samo uvnitř, zvenčí se k němu dostat nejde.
  final bool zdedit;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: zdedit
            ? null
            : AppTextStyles.cardBody.copyWith(color: context.palette.text),
        children: [
          for (final c in castiTextu(text))
            TextSpan(
              text: c.text,
              style: c.tucne
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null,
            ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// Hláška přes obrazovku (seznam zakázek, plánovač, detail): ikona
/// v barvě tónu, nadpis a text s tučnou částí.
class HlaskaChyby extends StatelessWidget {
  const HlaskaChyby(this.zobrazeni, {super.key});

  final ZobrazeniChyby zobrazeni;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final nadpis = zobrazeni.nadpis;
    return Column(
      key: const Key('hlaska-chyby'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ikonaHlasky(zobrazeni),
          size: 44,
          color: barvaTonu(context, zobrazeni.ton),
        ),
        const SizedBox(height: Insets.base),
        if (nadpis != null) ...[
          Text(
            nadpis,
            textAlign: TextAlign.center,
            style: AppTextStyles.sectionTitle.copyWith(color: palette.text),
          ),
          const SizedBox(height: Insets.sm),
        ],
        TextHlasky(zobrazeni.text),
      ],
    );
  }
}

/// Okno s hláškou a tlačítkem OK - nepovedený zápis, který služba popsala
/// formátovaně (jinak stačí lišta dole).
Future<void> ukazHlaskuChyby(BuildContext context, ZobrazeniChyby z) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog.adaptive(
      key: const Key('okno-hlasky-chyby'),
      title: Column(
        children: [
          Icon(ikonaHlasky(z), color: barvaTonu(context, z.ton), size: 36),
          if (z.nadpis != null) ...[
            const SizedBox(height: Insets.sm),
            Text(z.nadpis!, textAlign: TextAlign.center),
          ],
        ],
      ),
      content: Padding(
        padding: const EdgeInsets.only(top: Insets.xs),
        child: TextHlasky(z.text, zdedit: true),
      ),
      actions: [
        TextButton(
          key: const Key('okno-hlasky-chyby-ok'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// Chyba zápisu: formátovaná hláška oknem, ostatní lištou dole jako dřív.
void ukazChybuZapisu(BuildContext context, Object chyba) {
  final z = zobrazeniChyby(chyba);
  if (z != null) {
    ukazHlaskuChyby(context, z);
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$chyba')));
}
