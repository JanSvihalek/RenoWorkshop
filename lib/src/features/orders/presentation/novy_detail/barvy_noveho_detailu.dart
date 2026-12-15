import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Barvy nového detailu zakázky podle návrhu z Claude Design (1. 12. 2026).
/// Platí jen v novém detailu - zbytek aplikace má svou paletu, sjednotí se
/// až po přechodu (Jan). Tmavý vzhled je odvozený: panel zůstává navy,
/// obsah je tmavý. Stejné barvy má web (styly/novy-detail.css).
@immutable
class BarvyNovehoDetailu {
  const BarvyNovehoDetailu({
    required this.panel,
    required this.panelLinka,
    required this.panelText,
    required this.panelTextTlumeny,
    required this.panelTlacitko,
    required this.panelAkcent,
    required this.panelJantar,
    required this.primarni,
    required this.primarniText,
    required this.kartaKrokuPozadi,
    required this.kartaKrokuOkraj,
    required this.prstenec,
    required this.pozadi,
    required this.karta,
    required this.okrajKarty,
    required this.okrajTlacitka,
    required this.text,
    required this.textSekundarni,
    required this.textTerciarni,
    required this.poznamkaPozadi,
    required this.vlajka,
    required this.mimoPlanPozadi,
    required this.mimoPlanText,
    required this.cervenaPozadi,
    required this.cervenaText,
    required this.zelena,
    required this.spzProuzek,
  });

  /// Tmavý levý panel (tablet) a hlavička (telefon).
  final Color panel;
  final Color panelLinka;
  final Color panelText;
  final Color panelTextTlumeny;
  final Color panelTlacitko;
  final Color panelAkcent;

  /// Zvýraznění v panelu - obálka nepřiřazena.
  final Color panelJantar;

  /// Jediné plné tlačítko (Dokončit), body osy, odkazy.
  final Color primarni;
  final Color primarniText;

  /// Karta právě probíhajícího kroku.
  final Color kartaKrokuPozadi;
  final Color kartaKrokuOkraj;
  final Color prstenec;

  final Color pozadi;
  final Color karta;
  final Color okrajKarty;
  final Color okrajTlacitka;
  final Color text;
  final Color textSekundarni;
  final Color textTerciarni;

  /// Poznámka s vlajkou.
  final Color poznamkaPozadi;
  final Color vlajka;

  /// Jantarový štítek kroku (dříve i „Mimo plán“).
  final Color mimoPlanPozadi;
  final Color mimoPlanText;

  /// Červený štítek kroku - nezahájeno nebo přes plán, řešit teď.
  /// Jantarový štítek má barvy mimoPlan*.
  final Color cervenaPozadi;
  final Color cervenaText;

  /// Hotový krok.
  final Color zelena;

  /// Modrý proužek na SPZ.
  final Color spzProuzek;

  static const svetle = BarvyNovehoDetailu(
    panel: Color(0xFF0E1B2C),
    panelLinka: Color(0xFF2C3D55),
    panelText: Color(0xFFFFFFFF),
    panelTextTlumeny: Color(0xFFA9B8CA),
    panelTlacitko: Color(0xFF1C2E47),
    panelAkcent: Color(0xFF8FC1FF),
    panelJantar: Color(0xFFF5C26B),
    primarni: Color(0xFF1F6FD1),
    primarniText: Color(0xFF174F96),
    kartaKrokuPozadi: Color(0xFFEEF5FE),
    kartaKrokuOkraj: Color(0xFFC9DCF5),
    prstenec: Color(0xFFCFE2FB),
    pozadi: Color(0xFFF2F4F7),
    karta: Color(0xFFFFFFFF),
    okrajKarty: Color(0xFFDDE2E8),
    okrajTlacitka: Color(0xFFC5CDD6),
    text: Color(0xFF0E1B2C),
    textSekundarni: Color(0xFF5B6675),
    textTerciarni: Color(0xFF3A4655),
    poznamkaPozadi: Color(0xFFFFF4E0),
    vlajka: Color(0xFFC27A00),
    mimoPlanPozadi: Color(0xFFFFE7BA),
    mimoPlanText: Color(0xFF6B4300),
    cervenaPozadi: Color(0xFFFDE8E8),
    cervenaText: Color(0xFFB42318),
    zelena: Color(0xFF1E8A4C),
    spzProuzek: Color(0xFF1E3FA8),
  );

  /// Odvozené pro tmavý vzhled - kontrast textu aspoň 4,5:1.
  static const tmave = BarvyNovehoDetailu(
    panel: Color(0xFF0A1420),
    panelLinka: Color(0xFF26364C),
    panelText: Color(0xFFFFFFFF),
    panelTextTlumeny: Color(0xFFA9B8CA),
    panelTlacitko: Color(0xFF1A2B42),
    panelAkcent: Color(0xFF8FC1FF),
    panelJantar: Color(0xFFF5C26B),
    primarni: Color(0xFF4C8FE0),
    primarniText: Color(0xFF8FC1FF),
    kartaKrokuPozadi: Color(0xFF13243A),
    kartaKrokuOkraj: Color(0xFF26456C),
    prstenec: Color(0xFF26456C),
    pozadi: Color(0xFF0F1620),
    karta: Color(0xFF17202C),
    okrajKarty: Color(0xFF2A3644),
    okrajTlacitka: Color(0xFF3A4757),
    text: Color(0xFFE8EDF3),
    textSekundarni: Color(0xFFA3AFBD),
    textTerciarni: Color(0xFFC4CDD8),
    poznamkaPozadi: Color(0xFF3A2E14),
    vlajka: Color(0xFFF5C26B),
    mimoPlanPozadi: Color(0xFF4A3A14),
    mimoPlanText: Color(0xFFFFE7BA),
    cervenaPozadi: Color(0xFF4A1C1C),
    cervenaText: Color(0xFFFFB4AB),
    zelena: Color(0xFF4CC184),
    spzProuzek: Color(0xFF3D63D6),
  );

  static BarvyNovehoDetailu of(BuildContext context) =>
      context.isDarkMode ? tmave : svetle;
}

/// Zaoblení a rozměry nového detailu.
abstract final class RozmeryNovehoDetailu {
  /// Od téhle šířky DETAILU dva sloupce s levým panelem, pod ní telefon.
  /// Návrh počítal s 900, ale detail vedle seznamu má na běžném iPadu
  /// kolem 700 px - Jan 1. 12. zvolil panel už od 700 (varianta A).
  static const sirkaTabletu = 700.0;
  static const sirkaPanelu = 300.0;
  static const zaobleniKartyTablet = 16.0;
  static const zaobleniKartyTelefon = 14.0;
  static const zaobleniTlacitka = 10.0;

  /// Nejmenší dotykový cíl.
  static const dotyk = 44.0;
}
