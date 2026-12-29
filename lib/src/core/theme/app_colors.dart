import 'package:flutter/material.dart';

/// Firemní paleta RenoWorkshop (BMW-inspirovaná, není oficiální BMW branding).
///
/// Hodnoty odpovídají design tokenům z návrhu. Barvy, které se liší mezi
/// světlým a tmavým režimem, žijí v [AppPalette] (ThemeExtension) - tahle
/// třída obsahuje jen konstanty nezávislé na režimu.
abstract final class AppColors {
  /// App bar, primární tlačítka, aktivní tab. Konstantní v obou režimech.
  static const Color primary = Color(0xFF031E49);

  /// Akcent - aktivní stav "V diagnostice", odkazy, avatar v hlavičce.
  static const Color accent = Color(0xFF4599FE);

  /// Blokované stavy ("Čeká na díly"), zpožděný termín.
  static const Color danger = Color(0xFFEE0405);

  /// Plochy karet ve světlém režimu.
  static const Color surfaceWhite = Color(0xFFFFFDFE);

  /// Primární text ve světlém režimu.
  static const Color ink = Color(0xFF2D4046);

  /// Hairline, neutrální plochy, dokončené kroky timeline.
  static const Color neutralLight = Color(0xFFB8CAD1);

  // Odvozené / doplňkové odstíny.
  static const Color loginGradientTop = Color(0xFF0A2A5C);
  static const Color loginGradientBottom = Color(0xFF02142F);

  /// Přihlášení na tmavém přechodu (telefon a levý panel tabletu) - stejné
  /// ve světlém i tmavém vzhledu.
  static const Color loginTlacitko = Color(0xFF152A4B);
  static const Color loginTlacitkoOkraj = Color(0xFF47618A);
  static const Color loginVedlejsi = Color(0xFFB4C2D3);
  static const Color loginVerze = Color(0xFF93A5BB);

  /// Žluté upozornění na tmavém podkladu a na světlém.
  static const Color upozorneniTmave = Color(0xFF26303F);
  static const Color upozorneniTmaveOkraj = Color(0xFF7A6840);
  static const Color upozorneniTmaveText = Color(0xFFE3EAF2);
  static const Color upozorneniZluta = Color(0xFFF5C26B);
  static const Color upozorneniSvetle = Color(0xFFFFF4E0);
  static const Color upozorneniSvetleOkraj = Color(0xFFEBCF97);
  static const Color upozorneniSvetleNadpis = Color(0xFF6B4300);

  /// Text na žlutém štítku Ukázková data.
  static const Color stitekUkazkyText = Color(0xFF3D2700);
  static const Color repairBlue = Color(0xFF1668C9);
  static const Color qualityBlue = Color(0xFF0B3E7A);
  static const Color readyGreen = Color(0xFF1E7A5A);
  static const Color pickedUpGrey = Color(0xFF8FA3AC);

  /// Stav z Heliosu. Zelená schválně - Helios má zelenou, takže je na
  /// první pohled poznat, který údaj je z ERP a který z dílny.
  /// Pruh "Ukázková data" - nesmí splynout s ničím, co znamená ostrá data.
  static const Color ukazkovaData = Color(0xFFFFB900);

  /// Odhlásit - [danger] má na bílé jen 4,45 : 1 a na tmavé 3,6 : 1.
  static Color odhlasit(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFFF7A7A)
      : const Color(0xFFD40304);

  static const Color heliosGreen = Color(0xFF2E7D32);

  /// Zelená Heliosu na tmavém podkladu - tmavá by tam nebyla čitelná.
  static const Color heliosGreenOnDark = Color(0xFF7CC47F);

  /// Zelená Heliosu pro text a okraje podle světlého/tmavého vzhledu.
  static Color heliosZelena(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? heliosGreenOnDark
      : heliosGreen;

  /// Dokumenty ze serveru ISPI (ISTA/ISPA/AWP) - světle modrá, ať se
  /// odliší od dílny i od Heliosu. Jako na webu.
  static const Color ispiBlue = Color(0xFF0288D1);
  static const Color ispiBlueOnDark = Color(0xFF4FC3F7);

  static Color ispiModra(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? ispiBlueOnDark
      : ispiBlue;
  static const Color mutedLight = Color(0xFF6B818A);
  static const Color muted2Light = Color(0xFF3D545C);
  static const Color plateLight = Color(0xFFE4EBEE);
  static const Color avatarLight = Color(0xFFD3DFE4);
  static const Color bgLight = Color(0xFFF2F5F7);
  static const Color bgDark = Color(0xFF04121F);
  static const Color cardDark = Color(0xFF10222E);

  // Microsoft brand (login SSO tlačítko).
  static const Color msRed = Color(0xFFF25022);
  static const Color msGreen = Color(0xFF7FBA00);
  static const Color msBlue = Color(0xFF00A4EF);
  static const Color msYellow = Color(0xFFFFB900);
}

/// Barvy závislé na režimu (light/dark). Čte se přes `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.card,
    required this.text,
    required this.muted,
    required this.muted2,
    required this.hairline,
    required this.hairline2,
    required this.plate,
    required this.avatar,
    required this.cardShadow,
    required this.hlavicka,
    required this.naHlavicce,
    required this.naHlavicceTlumene,
    required this.hlavickaPrvek,
    required this.hlavickaOkraj,
  });

  final Color background;
  final Color card;
  final Color text;
  final Color muted;
  final Color muted2;
  final Color hairline;
  final Color hairline2;

  /// Pozadí SPZ chipu.
  final Color plate;

  /// Pozadí avataru mechanika v seznamu.
  final Color avatar;

  /// Stín karty - v tmavém režimu prázdný seznam.
  final List<BoxShadow> cardShadow;

  /// Pozadí hlaviček obrazovek a boční lišty. Ve tmavém režimu firemní
  /// navy, ve světlém bílá - tmavý pruh by ve světlém vzhledu svítil.
  final Color hlavicka;

  /// Nadpisy a ikony v hlavičce.
  final Color naHlavicce;

  /// Vedlejší text v hlavičce (počty, e-mail, popisky).
  final Color naHlavicceTlumene;

  /// Podklad prvků v hlavičce - vyhledávací pole, karta uživatele, chipy.
  final Color hlavickaPrvek;

  /// Okraj prvků v hlavičce a linka pod hlavičkou ve světlém režimu.
  final Color hlavickaOkraj;

  static const AppPalette light = AppPalette(
    background: AppColors.bgLight,
    card: AppColors.surfaceWhite,
    text: AppColors.ink,
    muted: AppColors.mutedLight,
    muted2: AppColors.muted2Light,
    hairline: Color(0x172D4046), // rgba(45,64,70,.09)
    hairline2: Color(0x2E2D4046), // rgba(45,64,70,.18)
    plate: AppColors.plateLight,
    avatar: AppColors.avatarLight,
    cardShadow: [
      BoxShadow(
        color: Color(0x0D2D4046), // rgba(45,64,70,.05)
        blurRadius: 2,
        offset: Offset(0, 1),
      ),
    ],
    hlavicka: AppColors.surfaceWhite,
    naHlavicce: AppColors.primary,
    naHlavicceTlumene: AppColors.mutedLight,
    hlavickaPrvek: AppColors.bgLight,
    hlavickaOkraj: Color(0x2E2D4046), // rgba(45,64,70,.18)
  );

  static const AppPalette dark = AppPalette(
    background: AppColors.bgDark,
    card: AppColors.cardDark,
    text: AppColors.surfaceWhite,
    muted: AppColors.pickedUpGrey,
    muted2: AppColors.neutralLight,
    hairline: Color(0x17FFFFFF), // rgba(255,255,255,.09)
    hairline2: Color(0x38FFFFFF), // rgba(255,255,255,.22)
    plate: Color(0x17FFFFFF),
    avatar: Color(0x1FFFFFFF), // rgba(255,255,255,.12)
    cardShadow: [],
    hlavicka: AppColors.primary,
    naHlavicce: Colors.white,
    naHlavicceTlumene: Color(0xB3FFFFFF), // white 70 %
    hlavickaPrvek: Color(0x1AFFFFFF), // white 10 %
    hlavickaOkraj: Color(0x2EFFFFFF), // white 18 %
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? card,
    Color? text,
    Color? muted,
    Color? muted2,
    Color? hairline,
    Color? hairline2,
    Color? plate,
    Color? avatar,
    List<BoxShadow>? cardShadow,
    Color? hlavicka,
    Color? naHlavicce,
    Color? naHlavicceTlumene,
    Color? hlavickaPrvek,
    Color? hlavickaOkraj,
  }) {
    return AppPalette(
      background: background ?? this.background,
      card: card ?? this.card,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      muted2: muted2 ?? this.muted2,
      hairline: hairline ?? this.hairline,
      hairline2: hairline2 ?? this.hairline2,
      plate: plate ?? this.plate,
      avatar: avatar ?? this.avatar,
      cardShadow: cardShadow ?? this.cardShadow,
      hlavicka: hlavicka ?? this.hlavicka,
      naHlavicce: naHlavicce ?? this.naHlavicce,
      naHlavicceTlumene: naHlavicceTlumene ?? this.naHlavicceTlumene,
      hlavickaPrvek: hlavickaPrvek ?? this.hlavickaPrvek,
      hlavickaOkraj: hlavickaOkraj ?? this.hlavickaOkraj,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      muted2: Color.lerp(muted2, other.muted2, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      hairline2: Color.lerp(hairline2, other.hairline2, t)!,
      plate: Color.lerp(plate, other.plate, t)!,
      avatar: Color.lerp(avatar, other.avatar, t)!,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
      hlavicka: Color.lerp(hlavicka, other.hlavicka, t)!,
      naHlavicce: Color.lerp(naHlavicce, other.naHlavicce, t)!,
      naHlavicceTlumene: Color.lerp(
        naHlavicceTlumene,
        other.naHlavicceTlumene,
        t,
      )!,
      hlavickaPrvek: Color.lerp(hlavickaPrvek, other.hlavickaPrvek, t)!,
      hlavickaOkraj: Color.lerp(hlavickaOkraj, other.hlavickaOkraj, t)!,
    );
  }
}

/// Podklad hlavičky obrazovky: barva podle režimu a ve světlém linka dole,
/// ať se bílá hlavička neslije s šedým pozadím pod ní.
BoxDecoration dekoraceHlavicky(AppPalette palette) => BoxDecoration(
  color: palette.hlavicka,
  border: palette.hlavicka == AppColors.primary
      ? null
      : Border(bottom: BorderSide(color: palette.hairline2)),
);
